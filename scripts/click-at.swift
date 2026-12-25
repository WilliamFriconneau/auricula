// Clicks at a screen point with a real mouse event: a SwiftUI MenuBarExtra ignores the
// AXPress that System Events sends to its menu bar item, but it opens on a real click.
// Usage: click-at <x> <y>
import CoreGraphics
import Foundation

let args = CommandLine.arguments
guard args.count == 3, let x = Double(args[1]), let y = Double(args[2]) else {
    FileHandle.standardError.write(Data("usage: click-at <x> <y>\n".utf8))
    exit(2)
}
let point = CGPoint(x: x, y: y)
for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
    guard let event = CGEvent(mouseEventSource: nil, mouseType: type,
                              mouseCursorPosition: point, mouseButton: .left) else {
        FileHandle.standardError.write(Data("cannot build the mouse event\n".utf8))
        exit(1)
    }
    event.post(tap: .cghidEventTap)
    usleep(80_000)
}
