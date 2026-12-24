// SPDX-License-Identifier: GPL-3.0-or-later
//
// The hardware volume keys (and Fn-volume on keyboards that have it), applied to a screen
// whose volume Auricula controls by DDC/CI. The tap only exists while the user turned the
// option on for a verified screen; the macOS Accessibility permission is asked for when the
// option is switched on, never at launch. The event tap itself follows the well-known
// pattern of BackgroundMusic and AudioCap — see NOTICE.md.
import AppKit
import ApplicationServices
import Foundation
import AuriculaCore

final class KeyboardVolumeController {
    /// Set from the main thread by `update`; read on the tap thread.
    private let stateLock = NSLock()
    private var interceptEnabled = false
    private var muteEnabled = true

    private var port: CFMachPort?
    private var thread: Thread?
    /// The action, and whether Shift was held.
    var onAction: ((MediaKeyAction, Bool) -> Void)?

    var isOn: Bool { port != nil }

    /// Whether the keys are currently taken from macOS (once the tap runs).
    var intercepting: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return interceptEnabled
    }

    /// Whether macOS lets this app watch keys (Accessibility). `prompt` shows the system
    /// request at the moment the user switches the option on.
    static func accessibilityTrusted(prompt: Bool) -> Bool {
        if prompt {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue()
            return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
        return AXIsProcessTrusted()
    }

    /// Turns the takeover on. Returns false when the Accessibility permission is missing:
    /// the caller then leaves the option off and explains what to allow.
    @discardableResult
    func start() -> Bool {
        guard port == nil else { return true }
        guard Self.accessibilityTrusted(prompt: false) else { return false }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        // NX_SYSDEFINED (14): the system-defined events that carry the media keys.
        guard let p = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap,
                                        options: .defaultTap,
                                        eventsOfInterest: CGEventMask(1 << NSEvent.EventType.systemDefined.rawValue),
                                        callback: callback, userInfo: refcon)
        else { return false }
        port = p
        thread = Thread { [weak self] in
            guard let self else { return }
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, p, 0)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, CFRunLoopMode.commonModes)
            CGEvent.tapEnable(tap: p, enable: true)
            self.threadRunloop = CFRunLoopGetCurrent()
            repeat {
                CFRunLoopRunInMode(.defaultMode, 5, false)
            } while !Thread.current.isCancelled
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, CFRunLoopMode.commonModes)
        }
        thread?.name = "auricula.keys"
        thread?.start()
        return true
    }

    private var threadRunloop: CFRunLoop?

    func stop() {
        guard let port else { return }
        CFMachPortInvalidate(port)
        if let rl = threadRunloop { CFRunLoopStop(rl) }
        thread?.cancel()
        thread = nil
        self.port = nil
        threadRunloop = nil
    }

    /// Main thread: tells the tap whether the keys belong to Auricula right now (the option
    /// is on and the active output is a screen controlled by DDC/CI).
    func update(enabled: Bool, mute: Bool) {
        stateLock.lock()
        interceptEnabled = enabled
        muteEnabled = mute
        stateLock.unlock()
    }

    /// The callback runs on the tap thread.
    private let callback: CGEventTapCallBack = { _, type, event, refcon in
        guard let refcon else { return Unmanaged.passUnretained(event) }
        let controller = Unmanaged<KeyboardVolumeController>.fromOpaque(refcon).takeUnretainedValue()
        // nil from `handle` means "swallow this key": it must reach the system as nil.
        return controller.handle(type: type, event: event)
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // A tap whose permission was withdrawn stays off: it must not fight macOS for the keys.
            if let port, Self.accessibilityTrusted(prompt: false) { CGEvent.tapEnable(tap: port, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        // NX_SYSDEFINED media keys: key code and press state travel in data1.
        guard let nsEvent = NSEvent(cgEvent: event), nsEvent.type == .systemDefined,
              nsEvent.subtype.rawValue == 8,
              let mediaEvent = MediaKeyPolicy.event(data1: nsEvent.data1)
        else { return Unmanaged.passUnretained(event) }

        stateLock.lock()
        let intercept = interceptEnabled
        let mute = muteEnabled
        stateLock.unlock()
        guard intercept, MediaKeyPolicy.intercepts(mediaEvent, route: .ddc, keyboardControlEnabled: true),
              let action = MediaKeyPolicy.action(for: mediaEvent),
              action != .toggleMute || mute
        else { return Unmanaged.passUnretained(event) }

        let shift = event.flags.contains(.maskShift)
        DispatchQueue.main.async { [weak self] in self?.onAction?(action, shift) }
        // Swallow the event: the system volume HUD must not move a slider that does nothing.
        return nil
    }
}
