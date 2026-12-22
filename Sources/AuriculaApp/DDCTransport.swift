// SPDX-License-Identifier: GPL-3.0-or-later
// DDC/CI transport for screens connected over HDMI or DisplayPort. On Apple Silicon the
// monitor is reached through the private IOAVService I2C interface of its DCPAVServiceProxy,
// the same way m1ddc (MIT, https://github.com/waydabber/m1ddc) and MonitorControl
// (MIT, https://github.com/MonitorControl/MonitorControl) do it; see NOTICE.md.
// Intel Macs have no DCPAVServiceProxy: they report no DDC-capable screen here.
import Foundation
import CoreGraphics
import IOKit
import IOKit.graphics
import AuriculaCore

/// A connected screen that may accept DDC/CI commands.
struct DDCDisplay: Identifiable, Equatable {
    let id: CGDirectDisplayID
    let name: String
    let avService: AnyObject
    let chipAddress: UInt32

    static func == (a: DDCDisplay, b: DDCDisplay) -> Bool { a.id == b.id }
    var displayKey: DeviceKey { DeviceKey(coreAudioUID: "ddc-display-\(id)") }
}

/// Loads the private symbols once. Missing symbols (an Intel Mac, an unexpected macOS
/// version) leave the whole DDC path disabled rather than crashing.
private enum AVService {
    private static let iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
    private static let coreDisplay = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_NOW)

    static let createWithService: ((CFAllocator?, io_service_t) -> AnyObject?)? =
        symbol("IOAVServiceCreateWithService", from: iokit)
    static let readI2C: ((AnyObject?, UInt32, UInt32, UnsafeMutableRawPointer?, UInt32) -> kern_return_t)? =
        symbol("IOAVServiceReadI2C", from: iokit)
    static let writeI2C: ((AnyObject?, UInt32, UInt32, UnsafeMutableRawPointer?, UInt32) -> kern_return_t)? =
        symbol("IOAVServiceWriteI2C", from: iokit)
    static let displayInfo: ((CGDirectDisplayID) -> CFDictionary?)? =
        symbol("CoreDisplay_DisplayCreateInfoDictionary", from: coreDisplay)

    static var available: Bool { createWithService != nil && readI2C != nil && writeI2C != nil }

    private static func symbol<Fn>(_ name: String, from handle: UnsafeMutableRawPointer?) -> Fn? {
        guard let p = dlsym(handle, name) else { return nil }
        return unsafeBitCast(p, to: Fn.self)
    }
}

/// The screens online now, with the AV service each one answers on.
enum DisplayRegistry {
    static func onlineDisplays() -> [DDCDisplay] {
        guard AVService.available else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return [] }
        var found: [DDCDisplay] = []
        for id in ids.prefix(Int(count)) {
            if let d = display(id) { found.append(d) }
        }
        return found
    }

    /// One screen: its framebuffer service is found from the display's IORegistry location,
    /// then the DCPAVServiceProxy below it gives the AV service the I2C commands go through.
    private static func display(_ id: CGDirectDisplayID) -> DDCDisplay? {
        guard let info = AVService.displayInfo?(id) as? [String: Any],
              let location = info["IODisplayLocation"] as? String
        else { return nil }
        let adapter = IORegistryEntryCopyFromPath(kIOMainPortDefault, location as CFString)
        guard adapter != MACH_PORT_NULL else { return nil }
        defer { IOObjectRelease(adapter) }
        var adapterID: UInt64 = 0
        guard IORegistryEntryGetRegistryEntryID(adapter, &adapterID) == KERN_SUCCESS else { return nil }

        guard let proxy = findAVServiceProxy(framebufferID: adapterID) else { return nil }
        let chipAddress = isMCDP29XX(proxy) ? DDC.Address.chipMCDP29XX : DDC.Address.chipDefault
        let avService = AVService.createWithService?(kCFAllocatorDefault, proxy)
        IOObjectRelease(proxy)
        guard let avService else { return nil }
        return DDCDisplay(id: id, name: name(info: info, displayID: id),
                          avService: avService, chipAddress: chipAddress)
    }

    /// Walks the service plane: under the screen's own framebuffer, the DCPAVServiceProxy is
    /// the door to the monitor's I2C bus. The entry returned is retained by the caller.
    private static func findAVServiceProxy(framebufferID: UInt64) -> io_service_t? {
        let root = IORegistryGetRootEntry(kIOMainPortDefault)
        guard root != MACH_PORT_NULL else { return nil }
        var iterator = io_iterator_t(MACH_PORT_NULL)
        let made = IORegistryEntryCreateIterator(root, kIOServicePlane, kIORegistryIterateRecursively,
                                                 &iterator)
        IOObjectRelease(root)
        guard made == KERN_SUCCESS else { return nil }
        var found: io_service_t?
        var framebufferMatches = false
        var service = IOIteratorNext(iterator)
        while service != MACH_PORT_NULL {
            defer { IOObjectRelease(service); service = IOIteratorNext(iterator) }
            if IOObjectConformsTo(service, "IOMobileFramebuffer") != 0 {
                var fbID: UInt64 = 0
                framebufferMatches = IORegistryEntryGetRegistryEntryID(service, &fbID) == KERN_SUCCESS
                    && fbID == framebufferID
                continue
            }
            guard framebufferMatches else { continue }
            var name = [CChar](repeating: 0, count: 128)
            if IORegistryEntryGetName(service, &name) == KERN_SUCCESS, String(cString: name) == "DCPAVServiceProxy" {
                // Keep the reference the iterator gave: the loop's defer would release it.
                if IOObjectRetain(service) == KERN_SUCCESS { found = service }
                break
            }
        }
        IOObjectRelease(iterator)
        return found
    }

    /// Some Macs expose the monitor through an MCDP29xx proxy chip, which answers on a
    /// different I2C chip address.
    private static func isMCDP29XX(_ proxy: io_service_t) -> Bool {
        var parent = io_registry_entry_t(MACH_PORT_NULL)
        guard IORegistryEntryGetParentEntry(proxy, kIOServicePlane, &parent) == KERN_SUCCESS else { return false }
        defer { IOObjectRelease(parent) }
        guard let unmanaged = IORegistryEntryCreateCFProperty(parent, "EPICProviderClass" as CFString,
                                                               kCFAllocatorDefault, IOOptionBits(0))
        else { return false }
        let provider = unmanaged.takeRetainedValue()
        guard CFGetTypeID(provider) == CFStringGetTypeID() else { return false }
        let providerClass = unsafeBitCast(provider, to: CFString.self)
        return CFStringCompare(providerClass, "AppleDCPMCDP29XX" as CFString, []) == .compareEqualTo
    }

    private static func name(info: [String: Any], displayID: CGDirectDisplayID) -> String {
        if let attributes = info["DisplayAttributes"] as? [String: Any],
           let product = attributes["ProductAttributes"] as? [String: Any],
           let productID = product["ProductName"] as? String, !productID.isEmpty {
            return productID
        }
        let builtIn = CGDisplayIsBuiltin(displayID) != 0
        return builtIn ? "Built-in Display" : "Display \(displayID)"
    }
}

/// Volume and mute of one screen, by DDC/CI. All I/O runs on a serial background queue:
/// a command takes tens of milliseconds, never on the main thread.
protocol DDCVolumeControlling: AnyObject {
    /// The screen's answer for the volume, or nil when it did not answer at all.
    func readVolume() -> DDC.Reply?
    func writeVolume(_ raw: UInt16) -> Bool
    func readMute() -> DDC.Reply?
    func writeMute(_ on: Bool) -> Bool
}

final class RealDDCVolume: DDCVolumeControlling {
    private let display: DDCDisplay
    private let queue: DispatchQueue
    /// The I2C input address this screen answers on (0x51 on most screens, 0x50 on some).
    private var inputAddress: UInt8 = DDC.Address.inputDefault

    init(display: DDCDisplay) {
        self.display = display
        self.queue = DispatchQueue(label: "auricula.ddc.\(display.id)", qos: .utility)
    }

    func readVolume() -> DDC.Reply? { read(vcp: DDC.VCP.volume) }
    func readMute() -> DDC.Reply? { read(vcp: DDC.VCP.mute) }
    func writeVolume(_ raw: UInt16) -> Bool { write(vcp: DDC.VCP.volume, value: raw) }
    func writeMute(_ on: Bool) -> Bool { write(vcp: DDC.VCP.mute, value: UInt16(on ? 1 : 0)) }

    private func read(vcp: UInt8) -> DDC.Reply? {
        var result: DDC.Reply?
        queue.sync {
            // A DDC/CI reply needs at least 40 ms; retry a few times: screens are slow.
            // A screen that stays silent on 0x51 may answer on 0x50.
            for input in [DDC.Address.inputDefault, DDC.Address.inputAlternate] {
                for _ in 0..<4 {
                    usleep(50_000)
                    var buffer = [UInt8](repeating: 0, count: 12)
                    guard AVService.readI2C?(display.avService, display.chipAddress, UInt32(input),
                                             &buffer, 12) == KERN_SUCCESS else { return }
                    let reply = DDC.parseReply(buffer, vcp: vcp, inputAddress: input)
                    if reply != .invalid {
                        inputAddress = input
                        result = reply
                        return
                    }
                }
            }
        }
        return result
    }

    private func write(vcp: UInt8, value: UInt16) -> Bool {
        var ok = false
        queue.sync {
            let bytes = DDC.writePacket(vcp: vcp, value: value, inputAddress: inputAddress)
            bytes.withUnsafeBufferPointer { ptr in
                var written = false
                // Screens expect the command twice.
                for _ in 0..<2 {
                    usleep(10_000)
                    guard AVService.writeI2C?(display.avService, display.chipAddress, UInt32(inputAddress),
                                              UnsafeMutableRawPointer(mutating: ptr.baseAddress),
                                              UInt32(bytes.count)) == KERN_SUCCESS else {
                        written = false
                        return
                    }
                    written = true
                }
                ok = written
            }
        }
        return ok
    }
}

/// A scripted screen for the demo mode and the captures: it answers, or it does not.
final class DemoDDCVolume: DDCVolumeControlling {
    private(set) var current: UInt16
    private(set) var maximum: UInt16
    private(set) var muted: UInt16
    /// False plays a screen that ignores DDC/CI (volume not adjustable).
    let responds: Bool

    init(current: UInt16, maximum: UInt16 = 100, muted: UInt16 = 0, responds: Bool = true) {
        self.current = current
        self.maximum = maximum
        self.muted = muted
        self.responds = responds
    }

    func readVolume() -> DDC.Reply? { responds ? .value(current: current, maximum: maximum) : nil }
    func writeVolume(_ raw: UInt16) -> Bool {
        guard responds else { return false }
        current = min(maximum, raw)
        return true
    }
    func readMute() -> DDC.Reply? { responds ? .value(current: muted, maximum: 1) : nil }
    func writeMute(_ on: Bool) -> Bool {
        guard responds else { return false }
        muted = on ? 1 : 0
        return true
    }
}
