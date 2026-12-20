import CoreGraphics
import Foundation

/// Screen placement for the scrolling-capture pill.
///
/// `selection` is in screen-local points with a top-left origin (the same
/// coordinate space as the overlay view), while `screenFrame` and
/// `visibleFrame` use Cocoa's global bottom-left screen coordinates.
public enum ScrollPillPlacement {
    public static let gap: CGFloat = 8
    public static let verticalMargin: CGFloat = 6
    public static let horizontalMargin: CGFloat = 8

    public static func origin(
        selection: CGRect,
        screenFrame: CGRect,
        visibleFrame: CGRect,
        panelSize: CGSize
    ) -> CGPoint {
        let selectionTop = screenFrame.maxY - selection.minY
        let selectionBottom = screenFrame.maxY - selection.maxY

        // Prefer just above the selection, fall back below it, then clamp.
        var y = selectionTop + gap
        if y + panelSize.height > visibleFrame.maxY - verticalMargin {
            y = selectionBottom - panelSize.height - gap
        }
        if y < visibleFrame.minY + verticalMargin {
            y = min(
                selectionTop - panelSize.height - gap,
                visibleFrame.maxY - panelSize.height - verticalMargin
            )
        }
        y = min(
            max(y, visibleFrame.minY + verticalMargin),
            max(visibleFrame.minY + verticalMargin, visibleFrame.maxY - panelSize.height - verticalMargin)
        )

        var x = screenFrame.minX + selection.midX - panelSize.width / 2
        let minX = visibleFrame.minX + horizontalMargin
        let maxX = max(minX, visibleFrame.maxX - panelSize.width - horizontalMargin)
        x = min(max(x, minX), maxX)
        return CGPoint(x: x, y: y)
    }
}
