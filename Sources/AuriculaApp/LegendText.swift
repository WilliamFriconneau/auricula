// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// A legend made of several parts: on one line, separated by dots, when it fits; otherwise split
/// between parts, so that no line starts or ends on a dot.
struct LegendText: View {
    let parts: [String]

    var body: some View {
        let layouts = Self.layouts(parts)
        ViewThatFits(in: .horizontal) {
            Text(layouts.oneLine)
            Text(layouts.lastApart)
            Text(layouts.onePerLine)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The three layouts, from the widest to the narrowest.
    static func layouts(_ parts: [String]) -> (oneLine: String, lastApart: String, onePerLine: String) {
        let oneLine = parts.joined(separator: Loc.separator)
        let head = parts.dropLast().joined(separator: Loc.separator)
        let lastApart = [head, parts.last ?? ""].filter { !$0.isEmpty }.joined(separator: "\n")
        return (oneLine, lastApart, parts.joined(separator: "\n"))
    }
}
