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
    /// The display's IORegistry "EDID UUID": the string a DisplayPort/HDMI audio device
    /// carries as its CoreAudio UID (verified byte-for-byte by the MacQ project, MIT).
    let edidUUID: String?
    let avService: CFTypeRef
    let chipAddress: UInt32

    static func == (a: DDCDisplay, b: DDCDisplay) -> Bool { a.id == b.id }
    var displayKey: DeviceKey { DeviceKey(coreAudioUID: "ddc-display-\(id)") }
}

/// Loads the private symbols once. The C function pointers need `@convention(c)`, and the
/// two "Create" functions return a retained CF object: `Unmanaged` + `takeRetainedValue()`.
/// Missing symbols (an Intel Mac, an unexpected macOS version) leave the whole DDC path
/// disabled rather than crashing.
private enum AVService {
    private static let iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
    private static let coreDisplay = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_NOW)

    typealias CreateFn = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    typealias ReadI2CFn = @convention(c) (CFTypeRef?, UInt32, UInt32, UnsafeMutableRawPointer?, UInt32) -> kern_return_t
    typealias WriteI2CFn = @convention(c) (CFTypeRef?, UInt32, UInt32, UnsafeMutableRawPointer?, UInt32) -> kern_return_t
    typealias DisplayInfoFn = @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?

    static let createWithService: CreateFn? = symbol("IOAVServiceCreateWithService", from: iokit)
    static let readI2C: ReadI2CFn? = symbol("IOAVServiceReadI2C", from: iokit)
    static let writeI2C: WriteI2CFn? = symbol("IOAVServiceWriteI2C", from: iokit)
    static let displayInfo: DisplayInfoFn? = symbol("CoreDisplay_DisplayCreateInfoDictionary", from: coreDisplay)

    static var available: Bool { createWithService != nil && readI2C != nil && writeI2C != nil }

    private static func symbol<Fn>(_ name: String, from handle: UnsafeMutableRawPointer?) -> Fn? {
        guard let p = dlsym(handle, name) else { return nil }
        return unsafeBitCast(p, to: Fn.self)
    }

    /// The screen's info dictionary, or nil when the private entry point is missing.
    static func info(_ id: CGDirectDisplayID) -> [String: Any]? {
        displayInfo?(id)?.takeRetainedValue() as? [String: Any]
    }

    /// The AV service of an IORegistry entry, or nil. The reference is owned by the caller.
    static func makeService(_ entry: io_service_t) -> CFTypeRef? {
        createWithService?(kCFAllocatorDefault, entry)?.takeRetainedValue()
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
    /// Only a proxy that reports Location "External" (the physical screen) is used.
    private static func display(_ id: CGDirectDisplayID) -> DDCDisplay? {
        guard let info = AVService.info(id),
              let location = info["IODisplayLocation"] as? String
        else { return nil }
        let adapter = IORegistryEntryCopyFromPath(kIOMainPortDefault, location as CFString)
        guard adapter != MACH_PORT_NULL else { return nil }
        defer { IOObjectRelease(adapter) }
        var adapterID: UInt64 = 0
        guard IORegistryEntryGetRegistryEntryID(adapter, &adapterID) == KERN_SUCCESS else { return nil }

        // The property sits on the AppleCLCD2 node below the adapter, hence the recursive
        // search (the MacQ project, MIT, does the same).
        let edidUUID = searchProperty(adapter, "EDID UUID")

        guard let proxy = findAVServiceProxy(framebufferID: adapterID) else { return nil }
        defer { IOObjectRelease(proxy) }
        // The built-in display has its own proxy, Location "Internal": never used here.
        guard isExternal(proxy) else { return nil }
        let chipAddress = isMCDP29XX(proxy) ? DDC.Address.chipMCDP29XX : DDC.Address.chipDefault
        guard let avService = AVService.makeService(proxy) else { return nil }
        return DDCDisplay(id: id, name: name(info: info, displayID: id), edidUUID: edidUUID,
                          avService: avService, chipAddress: chipAddress)
    }

    /// A string property looked up recursively below an IORegistry entry.
    private static func searchProperty(_ entry: io_registry_entry_t, _ key: String) -> String? {
        guard let value = IORegistryEntrySearchCFProperty(entry, kIOServicePlane, key as CFString,
                                                          kCFAllocatorDefault,
                                                          IOOptionBits(kIORegistryIterateRecursively))
        else { return nil }
        return (value as Any) as? String
    }

    /// True when the proxy's "Location" property says "External": the physical screen
    /// connected over HDMI or DisplayPort (MonitorControl and MacQ check the same).
    private static func isExternal(_ proxy: io_service_t) -> Bool {
        searchProperty(proxy, "Location") == "External"
    }

    /// Walks the service plane: under the screen's own framebuffer, the DCPAVServiceProxy is
    /// the door to the monitor's I2C bus. The entry returned is retained by the caller.
    private static func findAVServiceProxy(framebufferID: UInt64) -> io_service_t? {
        let root = IORegistryGetRootEntry(kIOMainPortDefault)
        guard root != MACH_PORT_NULL else { return nil }
        var iterator = io_iterator_t(MACH_PORT_NULL)
        let made = IORegistryEntryCreateIterator(root, kIOServicePlane,
                                                 IOOptionBits(kIORegistryIterateRecursively), &iterator)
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
        let property = IORegistryEntryCreateCFProperty(parent, "EPICProviderClass" as CFString,
                                                       kCFAllocatorDefault, 0)?.takeRetainedValue()
        return (property as? String) == "AppleDCPMCDP29XX"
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
    /// VCP 0x8D: 1 mutes the screen, 2 restores the sound (never 0).
    func writeVolume(_ raw: UInt16) -> Bool { write(vcp: DDC.VCP.volume, value: raw) }
    func writeMute(_ on: Bool) -> Bool { write(vcp: DDC.VCP.mute, value: on ? DDC.Mute.on : DDC.Mute.off) }

    /// The DDC/CI read protocol, as m1ddc runs it: the "Get VCP Feature" request is written
    /// twice, the reply is read after 50 ms, and the whole exchange is retried (4 times per
    /// input address, two input addresses). An I2C error or an invalid reply moves to the
    /// next attempt; an unsupported feature is taken at the screen's word, without asking
    /// again.
    private func read(vcp: UInt8) -> DDC.Reply? {
        var result: DDC.Reply?
        queue.sync {
            for input in [DDC.Address.inputDefault, DDC.Address.inputAlternate] {
                for attempt in 0..<4 {
                    if attempt > 0 { usleep(50_000) }
                    let request = DDC.readPacket(vcp: vcp, inputAddress: input)
                    guard send(request, inputAddress: input) else { continue }
                    usleep(50_000)
                    var buffer = [UInt8](repeating: 0, count: 12)
                    guard AVService.readI2C?(display.avService, display.chipAddress, UInt32(input),
                                             &buffer, 12) == KERN_SUCCESS else { continue }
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

    /// Writes the bytes twice, 10 ms apart, as the specification asks. Returns false as soon
    /// as an I2C write fails, so a dead screen is reported after one attempt, not two.
    private func send(_ bytes: [UInt8], inputAddress: UInt8) -> Bool {
        bytes.withUnsafeBufferPointer { ptr in
            for _ in 0..<2 {
                usleep(10_000)
                guard AVService.writeI2C?(display.avService, display.chipAddress, UInt32(inputAddress),
                                          UnsafeMutableRawPointer(mutating: ptr.baseAddress),
                                          UInt32(bytes.count)) == KERN_SUCCESS else { return false }
            }
            return true
        }
    }

    /// A "Set VCP Feature" command, sent twice.
    private func write(vcp: UInt8, value: UInt16) -> Bool {
        var ok = false
        queue.sync {
            let bytes = DDC.writePacket(vcp: vcp, value: value, inputAddress: inputAddress)
            ok = send(bytes, inputAddress: inputAddress)
        }
        return ok
    }
}

/// A scripted screen for the demo mode and the captures: it answers, or it does not.
final class DemoDDCVolume: DDCVolumeControlling {
    private(set) var current: UInt16
    private(set) var maximum: UInt16
    /// The mute VCP value: 1 when muted, 2 when the sound is on.
    private(set) var muted: UInt16
    /// False plays a screen that ignores DDC/CI (volume not adjustable).
    let responds: Bool

    init(current: UInt16, maximum: UInt16 = 100, muted: UInt16 = DDC.Mute.off, responds: Bool = true) {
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
    func readMute() -> DDC.Reply? { responds ? .value(current: muted, maximum: 2) : nil }
    func writeMute(_ on: Bool) -> Bool {
        guard responds else { return false }
        muted = on ? DDC.Mute.on : DDC.Mute.off
        return true
    }
}
