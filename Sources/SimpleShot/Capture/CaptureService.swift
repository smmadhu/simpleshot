import AppKit
import ScreenCaptureKit

struct WindowInfo {
    let id: CGWindowID
    let owner: String
    let name: String
    let frame: CGRect // global screen coordinates, top-left origin
    let layer: Int
}

struct CapturedScreen {
    let screen: NSScreen
    let image: CGImage
    let scale: CGFloat
    let windows: [WindowInfo]
}

enum CaptureError: LocalizedError {
    case displayNotFound
    case badImage

    var errorDescription: String? {
        switch self {
        case .displayNotFound:
            return "The display could not be found by ScreenCaptureKit."
        case .badImage:
            return "The captured image was invalid."
        }
    }
}

@MainActor
enum CaptureService {
    static func screen(containing point: NSPoint) -> NSScreen {
        NSScreen.screens.first(where: { $0.frame.contains(point) })
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }

    static func capture(screen: NSScreen, includeCursor: Bool) async throws -> CapturedScreen {
        let displayID = screen.displayID
        let content = try await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: true
        )

        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw CaptureError.displayNotFound
        }

        let ourPID = ProcessInfo.processInfo.processIdentifier
        let excluded = content.windows.filter {
            $0.owningApplication?.processID == ourPID
        }

        let filter = SCContentFilter(display: display, excludingWindows: excluded)
        let configuration = SCStreamConfiguration()
        let scale = screen.backingScaleFactor
        configuration.width = Int((screen.frame.width * scale).rounded())
        configuration.height = Int((screen.frame.height * scale).rounded())
        configuration.showsCursor = includeCursor
        configuration.captureResolution = .best
        configuration.scalesToFit = false

        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: configuration
        )

        return CapturedScreen(
            screen: screen,
            image: image,
            scale: scale,
            windows: onScreenWindows(excluding: ourPID)
        )
    }

    /// Captures one region of a display and returns just those pixels.
    static func captureRegion(
        screen: NSScreen,
        rect: CGRect,
        includeCursor: Bool
    ) async throws -> CGImage {
        let captured = try await capture(screen: screen, includeCursor: includeCursor)
        let scale = captured.scale
        let pixelWidth = Int((rect.width * scale).rounded())
        let pixelHeight = Int((rect.height * scale).rounded())
        guard pixelWidth > 0, pixelHeight > 0 else { throw CaptureError.badImage }
        let cropRect = CGRect(
            x: (rect.minX * scale).rounded(),
            y: (rect.minY * scale).rounded(),
            width: CGFloat(pixelWidth),
            height: CGFloat(pixelHeight)
        ).integral
        guard let cropped = captured.image.cropping(to: cropRect) else {
            throw CaptureError.badImage
        }
        return cropped
    }

    /// Snapshot of the windows currently on screen, in front-to-back order.
    /// Used only to highlight a window under the pointer; the pixels come from
    /// the frozen screen capture.
    private static func onScreenWindows(excluding pid: pid_t) -> [WindowInfo] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        let ignoredOwners: Set<String> = [
            "Window Server", "Dock", "SystemUIServer", "Control Center",
            "Notification Center", "Spotlight", "loginwindow", "SimpleShot"
        ]

        var result: [WindowInfo] = []
        for info in raw {
            guard let ownerPID = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  ownerPID != pid else { continue }

            guard let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue,
                  layer >= 0, layer <= 3 else { continue }

            guard let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let x = (bounds["X"] as? NSNumber)?.doubleValue,
                  let y = (bounds["Y"] as? NSNumber)?.doubleValue,
                  let width = (bounds["Width"] as? NSNumber)?.doubleValue,
                  let height = (bounds["Height"] as? NSNumber)?.doubleValue,
                  width >= 60, height >= 40 else { continue }

            let owner = info[kCGWindowOwnerName as String] as? String ?? ""
            if ignoredOwners.contains(owner) { continue }

            let alpha = (info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1
            if alpha < 0.1 { continue }

            let windowNumber = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value ?? 0
            let name = info[kCGWindowName as String] as? String ?? ""

            result.append(
                WindowInfo(
                    id: CGWindowID(windowNumber),
                    owner: owner.isEmpty ? "Window" : owner,
                    name: name,
                    frame: CGRect(x: x, y: y, width: width, height: height),
                    layer: layer
                )
            )
        }
        return result
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return (deviceDescription[key] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
    }
}
