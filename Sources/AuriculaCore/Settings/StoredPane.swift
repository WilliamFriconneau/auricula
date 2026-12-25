// SPDX-License-Identifier: GPL-3.0-or-later

/// The Settings pane saved by an earlier version, under the name it has now.
public enum StoredPane {
    /// The microphone settings now live in "general"; any other unknown name opens the first pane.
    public static func current(_ stored: String?) -> String {
        switch stored {
        case "limiteur", "general", "permissions": stored!
        case "micro": "general"
        default: "casques"
        }
    }
}
