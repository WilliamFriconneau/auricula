// SPDX-License-Identifier: GPL-3.0-or-later
import CoreBluetooth
import Foundation
import IOBluetooth
import AuriculaCore

/// Airoha RACE over BLE GATT. Only reaches peripherals that are already connected to this Mac
/// and expose the Airoha service (`retrieveConnectedPeripherals`). Created only when the
/// user asks to read the earbuds, so the Bluetooth permission is never requested at launch.
final class BLERaceTransport: NSObject, ByteTransport, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let service = CBUUID(string: "5052494D-2DAB-0341-6972-6F6861424C45")
    static let txChar = CBUUID(string: "43484152-2DAB-3241-6972-6F6861424C45")
    static let rxChar = CBUUID(string: "43484152-2DAB-3141-6972-6F6861424C45")

    var onBytes: (([UInt8]) -> Void)?
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var tx: CBCharacteristic?
    private var pending: CheckedContinuation<String, Error>?

    /// Connects to the first connected peripheral exposing the Airoha service. Returns its name.
    func connect(timeout: TimeInterval = 10) async throws -> String {
        try await withCheckedThrowingContinuation { cont in
            pending = cont
            central = CBCentralManager(delegate: self, queue: .main)
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
                self?.finish(.failure(TransportError.timeout))
            }
        }
    }

    private func finish(_ result: Result<String, Error>) {
        guard let p = pending else { return }
        pending = nil
        p.resume(with: result)
    }

    func disconnect() {
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        tx = nil
    }

    func send(_ bytes: [UInt8]) throws {
        guard let peripheral, let tx else { throw TransportError.notConnected }
        let withResponse = tx.properties.contains(.write)
        let type: CBCharacteristicWriteType = withResponse ? .withResponse : .withoutResponse
        let chunk = max(20, min(240, peripheral.maximumWriteValueLength(for: type)))
        var i = 0
        while i < bytes.count {
            let part = Data(bytes[i..<min(bytes.count, i + chunk)])
            peripheral.writeValue(part, for: tx, type: type)
            i += chunk
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            guard let p = central.retrieveConnectedPeripherals(withServices: [BLERaceTransport.service]).first else {
                finish(.failure(TransportError.refused("No connected Airoha device found.")))
                return
            }
            peripheral = p
            p.delegate = self
            central.connect(p)
        case .unauthorized:
            finish(.failure(TransportError.refused("Bluetooth access is not allowed for Auricula.")))
        case .poweredOff, .unsupported:
            finish(.failure(TransportError.refused("Bluetooth is off or unavailable.")))
        default: break
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([BLERaceTransport.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        finish(.failure(error ?? TransportError.notConnected))
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let s = peripheral.services?.first(where: { $0.uuid == BLERaceTransport.service }) else {
            finish(.failure(TransportError.refused("The device does not offer the Airoha service."))); return
        }
        peripheral.discoverCharacteristics([BLERaceTransport.txChar, BLERaceTransport.rxChar], for: s)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let chars = service.characteristics ?? []
        tx = chars.first { $0.uuid == BLERaceTransport.txChar }
        guard tx != nil, let rx = chars.first(where: { $0.uuid == BLERaceTransport.rxChar }) else {
            finish(.failure(TransportError.refused("The device does not offer the RACE characteristics."))); return
        }
        peripheral.setNotifyValue(true, for: rx)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if let error { finish(.failure(error)) } else { finish(.success(peripheral.name ?? Loc.t("Airoha device"))) }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == BLERaceTransport.rxChar, let v = characteristic.value else { return }
        onBytes?([UInt8](v))
    }
}

/// Nothing / CMF control over RFCOMM. The channel is resolved through SDP, never hard-coded.
/// Only the RFCOMM channel is ever closed: closing the device connection would cut the audio link.
final class NothingRFCOMMTransport: NSObject, ByteTransport, IOBluetoothRFCOMMChannelDelegate {
    static let controlService = "aeac4a03-dff5-498f-843a-34487cf133eb"
    static let fastPairService = "df21fe2c-2515-4fdb-8886-f12c4d67927c"

    var onBytes: (([UInt8]) -> Void)?
    private var channel: IOBluetoothRFCOMMChannel?
    private var openCont: CheckedContinuation<Void, Error>?

    static func sdpUUID(_ string: String) -> IOBluetoothSDPUUID? {
        guard let u = UUID(uuidString: string) else { return nil }
        var bytes = u.uuid
        return withUnsafeBytes(of: &bytes) { IOBluetoothSDPUUID(bytes: $0.baseAddress, length: 16) }
    }

    /// Paired, connected devices whose cached SDP records list the Nothing control service.
    static func candidates() -> [IOBluetoothDevice] {
        guard let uuid = sdpUUID(controlService) else { return [] }
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return paired.filter { $0.isConnected() && $0.getServiceRecord(for: uuid) != nil }
    }

    func open(device: IOBluetoothDevice, service: String, timeout: TimeInterval = 8) async throws {
        guard let uuid = NothingRFCOMMTransport.sdpUUID(service),
              let record = device.getServiceRecord(for: uuid) else {
            throw TransportError.refused("The control service was not found on the device.")
        }
        var channelID: BluetoothRFCOMMChannelID = 0
        guard record.getRFCOMMChannelID(&channelID) == kIOReturnSuccess else {
            throw TransportError.refused("The device does not give an RFCOMM channel.")
        }
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            openCont = cont
            var ch: IOBluetoothRFCOMMChannel?
            let st = device.openRFCOMMChannelAsync(&ch, withChannelID: channelID, delegate: self)
            if st != kIOReturnSuccess { finishOpen(TransportError.refused(UserMessage("Could not open the connection (error %@).", String(st)))); return }
            channel = ch
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in self?.finishOpen(TransportError.timeout) }
        }
    }

    private func finishOpen(_ error: Error?) {
        guard let c = openCont else { return }
        openCont = nil
        if let error { c.resume(throwing: error) } else { c.resume() }
    }

    func close() {
        channel?.close()
        channel = nil
    }

    func send(_ bytes: [UInt8]) throws {
        guard let channel else { throw TransportError.notConnected }
        var data = bytes
        let st = data.withUnsafeMutableBytes { channel.writeSync($0.baseAddress, length: UInt16($0.count)) }
        guard st == kIOReturnSuccess else { throw TransportError.refused(UserMessage("Could not send to the device (error %@).", String(st))) }
    }

    func rfcommChannelOpenComplete(_ rfcommChannel: IOBluetoothRFCOMMChannel!, status error: IOReturn) {
        finishOpen(error == kIOReturnSuccess ? nil : TransportError.refused(UserMessage("Could not open the connection (error %@).", String(error))))
    }

    func rfcommChannelData(_ rfcommChannel: IOBluetoothRFCOMMChannel!, data dataPointer: UnsafeMutableRawPointer!, length dataLength: Int) {
        guard let dataPointer else { return }
        onBytes?([UInt8](UnsafeRawBufferPointer(start: dataPointer, count: dataLength)))
    }

    func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
        channel = nil
    }
}

/// Reads the Fast Pair model id: open the Fast Pair service, take the first 7-byte frame,
/// bytes [4..6]; then close the channel.
enum FastPairProbe {
    static func modelId(device: IOBluetoothDevice) async -> String? {
        let t = NothingRFCOMMTransport()
        var buffer: [UInt8] = []
        let result: String? = await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
            var done = false
            func finish(_ v: String?) { if !done { done = true; cont.resume(returning: v) } }
            t.onBytes = { bytes in
                buffer += bytes
                if let id = NothingCatalog.fastPairModelId(fromFirstFrame: buffer) { finish(id) }
            }
            Task { @MainActor in
                do { try await t.open(device: device, service: NothingRFCOMMTransport.fastPairService) } catch { finish(nil) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { finish(nil) }
        }
        t.close()
        return result
    }
}
