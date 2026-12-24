// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import AppKit

/// The one accent colour of Auricula: the system accent colour, the same one Apple's own panels
/// use (System Settings > Appearance). No value is written here, so it follows the user's choice
/// and the light and dark appearances. The menu panel, the settings window and the renderings all
/// read it, and the native controls get it as their tint.
enum AuriculaAccent {
    static var color: Color { Color(nsColor: .controlAccentColor) }
}
