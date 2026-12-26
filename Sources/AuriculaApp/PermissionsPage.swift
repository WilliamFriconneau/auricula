// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI
import CoreBluetooth
import AuriculaCore

/// Reads and asks for the permissions. Reading never shows a macOS request.
@MainActor
enum Permissions {
    private static var bluetoothRequest: CBCentralManager?

    static func state(_ kind: PermissionKind) -> PermissionState {
        switch kind {
        case .accessibility:
            return PermissionPolicy.accessibility(trusted: KeyboardVolumeController.accessibilityTrusted(prompt: false))
        case .bluetooth:
            switch CBManager.authorization {
            case .allowedAlways: return .granted
            case .notDetermined: return .notAsked
            default: return .denied
            }
        case .systemAudio:
            return .unreadable
        }
    }

    /// Asks macOS where an app can ask, then opens the matching page of System Settings.
    static func allow(_ kind: PermissionKind) {
        let anchor: String
        switch kind {
        case .accessibility:
            // The request also adds the app to the list.
            _ = KeyboardVolumeController.accessibilityTrusted(prompt: true)
            anchor = "Privacy_Accessibility"
        case .bluetooth:
            if CBManager.authorization == .notDetermined {
                bluetoothRequest = CBCentralManager(delegate: nil, queue: nil)
                return
            }
            anchor = "Privacy_Bluetooth"
        case .systemAudio:
            anchor = "Privacy_ScreenCapture"
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// One line per permission, read again every second while shown.
struct PermissionRows: View {
    @ObservedObject var model: AppModel
    @State private var states: [PermissionKind: PermissionState] = [:]
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ForEach(PermissionKind.allCases) { kind in
            let state = states[kind] ?? demo(kind)
            LabeledContent {
                if state != .granted {
                    Button(state == .notAsked ? Loc.t("Allow…") : Loc.t("Open Settings…")) {
                        Permissions.allow(kind)
                    }
                    .buttonStyle(AuriculaSmallButtonStyle())
                    // Only the request needs a running app; opening the page of System Settings works
                    // in a demonstration too, and a button that greys itself out for that reason drew
                    // the same action twice, in two colours.
                    .disabled(!model.live && state == .notAsked)
                }
            } label: {
                Text(title(kind))
                Text(purpose(kind)).font(.footnote).foregroundStyle(Color.primary)
                // The state is a line of its own, at the size of a body text; the reason below it is
                // a note, and the window writes its notes one real step smaller (13 pt against 10).
                Text(label(state)).font(.body).foregroundStyle(Color.primary)
                if state == .unreadable {
                    Text(Loc.t("macOS does not let Auricula read this state."))
                        .font(.footnote).foregroundStyle(Color.primary)
                }
            }
        }
        .onAppear { refresh() }
        .onReceive(timer) { _ in refresh() }
    }

    private func refresh() {
        guard model.live else { return }
        for kind in PermissionKind.allCases {
            // The timer fires every second: publish the first reading and every real change only.
            if let changed = PermissionPublication.changed(from: states[kind], to: Permissions.state(kind)) {
                states[kind] = changed
            }
        }
        model.syncKeyboardPermission()
    }

    /// Fixed values for the renders, which touch nothing.
    private func demo(_ kind: PermissionKind) -> PermissionState {
        switch kind {
        case .accessibility: return .denied
        case .bluetooth: return .granted
        case .systemAudio: return .unreadable
        }
    }

    private func title(_ kind: PermissionKind) -> String {
        switch kind {
        case .accessibility: return Loc.t("Accessibility")
        case .bluetooth: return Loc.t("Bluetooth")
        case .systemAudio: return Loc.t("System audio recording")
        }
    }

    private func purpose(_ kind: PermissionKind) -> String {
        switch kind {
        case .accessibility: return Loc.t("Lets the keyboard volume keys control your screen.")
        case .bluetooth: return Loc.t("Lets Auricula read and change the settings of your earbuds.")
        case .systemAudio: return Loc.t("Lets the Precise limiter lower sound that is too loud. Nothing is recorded.")
        }
    }

    private func label(_ state: PermissionState) -> String {
        switch state {
        case .granted: return Loc.t("Allowed")
        case .denied: return Loc.t("Not allowed")
        case .notAsked: return Loc.t("Not asked yet")
        case .unreadable: return Loc.t("Unknown")
        }
    }
}

/// The page shown at first launch and in the Permissions tab.
struct PermissionsPage: View {
    let model: AppModel
    var body: some View {
        Form { Section { PermissionRows(model: model) } }
    }
}

/// The first-launch window: the permissions, then what goes to iCloud. Every permission can be
/// skipped; nothing is sent before "Continue".
struct WelcomeView: View {
    let model: AppModel
    /// False for the window shown once after the update: only the iCloud part.
    let permissions: Bool
    let done: () -> Void
    @State private var levelTests: Bool

    init(model: AppModel, permissions: Bool, done: @escaping () -> Void) {
        self.model = model
        self.permissions = permissions
        self.done = done
        _levelTests = State(initialValue: model.syncChoice.levelTests)
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Form {
                if permissions { Section { PermissionRows(model: model) } }
                Section("iCloud") {
                    Text(Loc.t("Your settings and level test results go to your iCloud Drive, to follow you on your Macs."))
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle(isOn: $levelTests) {
                        Text(Loc.t("Include level tests"))
                        Text(Loc.t("Health data: switch off to keep them on this Mac.")).foregroundStyle(Color.primary)
                    }
                }
            }
            .formStyle(.grouped)
            Button(Loc.t("Continue")) {
                model.answerSync(levelTests: levelTests)
                done()
            }
            .keyboardShortcut(.defaultAction)
            .padding([.trailing, .bottom], 20)
        }
        .frame(width: 540)
        .fixedSize(horizontal: false, vertical: true)
    }
}

@MainActor
enum PermissionsWindow {
    private static var window: NSWindow?

    static func show(model: AppModel, permissions: Bool = true) {
        let view = WelcomeView(model: model, permissions: permissions) { window?.close() }
        let w = NSWindow(contentViewController: NSHostingController(rootView: view))
        w.styleMask = [.titled, .closable]
        w.title = permissions ? Loc.t("Permissions") : "iCloud"
        w.isReleasedWhenClosed = false
        w.center()
        window?.close()
        window = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }
}
