import AppKit

// Tiny UI driver used only for automated testing of SimpleShot.
// Usage:
//   uitest move X Y
//   uitest click X Y
//   uitest drag X1 Y1 X2 Y2
//   uitest key KEYCODE [cmd|opt|shift|ctrl ...]

func number(_ string: String) -> CGFloat {
    CGFloat(Double(string) ?? 0)
}

func mousePoint(_ x: String, _ y: String) -> CGPoint {
    CGPoint(x: number(x), y: number(y))
}

func post(_ type: CGEventType, at point: CGPoint) {
    let event = CGEvent(
        mouseEventSource: nil,
        mouseType: type,
        mouseCursorPosition: point,
        mouseButton: .left
    )
    event?.post(tap: .cghidEventTap)
}

let args = CommandLine.arguments
guard args.count >= 2 else { exit(1) }

switch args[1] {
case "move":
    CGWarpMouseCursorPosition(mousePoint(args[2], args[3]))
    CGAssociateMouseAndMouseCursorPosition(1)

case "click":
    let point = mousePoint(args[2], args[3])
    CGWarpMouseCursorPosition(point)
    usleep(60_000)
    post(.leftMouseDown, at: point)
    usleep(40_000)
    post(.leftMouseUp, at: point)

case "drag":
    let start = mousePoint(args[2], args[3])
    let end = mousePoint(args[4], args[5])
    CGWarpMouseCursorPosition(start)
    usleep(80_000)
    post(.leftMouseDown, at: start)
    usleep(80_000)
    let steps = 24
    for index in 1...steps {
        let t = CGFloat(index) / CGFloat(steps)
        let point = CGPoint(
            x: start.x + (end.x - start.x) * t,
            y: start.y + (end.y - start.y) * t
        )
        post(.leftMouseDragged, at: point)
        usleep(12_000)
    }
    usleep(60_000)
    post(.leftMouseUp, at: end)

case "holddrag":
    let start = mousePoint(args[2], args[3])
    let end = mousePoint(args[4], args[5])
    let hold = useconds_t((Double(args[6]) ?? 1500) * 1000)
    CGWarpMouseCursorPosition(start)
    usleep(80_000)
    post(.leftMouseDown, at: start)
    usleep(80_000)
    let steps = 24
    for index in 1...steps {
        let t = CGFloat(index) / CGFloat(steps)
        let point = CGPoint(
            x: start.x + (end.x - start.x) * t,
            y: start.y + (end.y - start.y) * t
        )
        post(.leftMouseDragged, at: point)
        usleep(12_000)
    }
    usleep(hold)
    post(.leftMouseUp, at: end)

case "key":
    let code = CGKeyCode(UInt16(args[2]) ?? 0)
    var flags: CGEventFlags = []
    for modifier in args.dropFirst(3) {
        switch modifier {
        case "cmd": flags.insert(.maskCommand)
        case "opt": flags.insert(.maskAlternate)
        case "shift": flags.insert(.maskShift)
        case "ctrl": flags.insert(.maskControl)
        default: break
        }
    }
    let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)
    down?.flags = flags
    down?.post(tap: .cghidEventTap)
    usleep(40_000)
    let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)
    up?.flags = flags
    up?.post(tap: .cghidEventTap)

case "windows":
    let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
    let info = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
    for window in info {
        let owner = window[kCGWindowOwnerName as String] as? String ?? "?"
        let layer = window[kCGWindowLayer as String] as? Int ?? 0
        let bounds = window[kCGWindowBounds as String] as? [String: Any] ?? [:]
        guard args.count < 3 || owner.localizedCaseInsensitiveContains(args[2]) else { continue }
        print("\(owner) layer=\(layer) bounds=\(bounds)")
    }

default:
    exit(1)
}
