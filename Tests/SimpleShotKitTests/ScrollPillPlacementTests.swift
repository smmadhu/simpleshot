import CoreGraphics
import Foundation
import Testing
@testable import SimpleShotKit

@Suite("ScrollPillPlacement")
struct ScrollPillPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let visible = CGRect(x: 0, y: 0, width: 1512, height: 958)
    private let panel = CGSize(width: 360, height: 34)

    @Test func placesPillJustAboveSelection() {
        // Selection in top-left screen-local points: y 100...400.
        let selection = CGRect(x: 300, y: 100, width: 600, height: 300)
        let origin = ScrollPillPlacement.origin(
            selection: selection,
            screenFrame: screen,
            visibleFrame: visible,
            panelSize: panel
        )
        // selectionTop in Cocoa coords is 982 - 100 = 882; pill bottom sits 8 pt above.
        #expect(origin.y == 890)
        #expect(origin.x == selection.midX - panel.width / 2)
        #expect(origin.y >= visible.minY + ScrollPillPlacement.verticalMargin)
        #expect(origin.y + panel.height <= visible.maxY - ScrollPillPlacement.verticalMargin)
    }

    @Test func fallsBackBelowSelectionWhenNoRoomAbove() {
        // Selection touches the top of the screen.
        let selection = CGRect(x: 300, y: 0, width: 600, height: 200)
        let origin = ScrollPillPlacement.origin(
            selection: selection,
            screenFrame: screen,
            visibleFrame: visible,
            panelSize: panel
        )
        let selectionBottom = screen.maxY - selection.maxY // 782
        #expect(origin.y == selectionBottom - panel.height - ScrollPillPlacement.gap)
        #expect(origin.y + panel.height == selectionBottom - ScrollPillPlacement.gap)
    }

    @Test func clampsHorizontallyInsideVisibleFrame() {
        let leftSelection = CGRect(x: 0, y: 200, width: 40, height: 200)
        let left = ScrollPillPlacement.origin(
            selection: leftSelection,
            screenFrame: screen,
            visibleFrame: visible,
            panelSize: panel
        )
        #expect(left.x == visible.minX + ScrollPillPlacement.horizontalMargin)

        let rightSelection = CGRect(x: 1472, y: 200, width: 40, height: 200)
        let right = ScrollPillPlacement.origin(
            selection: rightSelection,
            screenFrame: screen,
            visibleFrame: visible,
            panelSize: panel
        )
        #expect(right.x + panel.width == visible.maxX - ScrollPillPlacement.horizontalMargin)
    }

    @Test func clampsVerticallyWhenSelectionLeavesNoRoom() {
        // Selection fills the whole visible area; neither side has room.
        let selection = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let origin = ScrollPillPlacement.origin(
            selection: selection,
            screenFrame: screen,
            visibleFrame: visible,
            panelSize: panel
        )
        #expect(origin.y >= visible.minY + ScrollPillPlacement.verticalMargin)
        #expect(origin.y + panel.height <= visible.maxY - ScrollPillPlacement.verticalMargin)
    }

    @Test func handlesSecondaryDisplayWithNegativeOrigin() {
        let secondScreen = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let secondVisible = CGRect(x: -1920, y: 0, width: 1920, height: 1055)
        let selection = CGRect(x: 100, y: 100, width: 500, height: 300)
        let origin = ScrollPillPlacement.origin(
            selection: selection,
            screenFrame: secondScreen,
            visibleFrame: secondVisible,
            panelSize: panel
        )
        // Center of selection in global x: -1920 + 350.
        #expect(origin.x == -1920 + 350 - panel.width / 2)
        #expect(origin.x >= secondVisible.minX + ScrollPillPlacement.horizontalMargin)
        #expect(origin.x + panel.width <= secondVisible.maxX - ScrollPillPlacement.horizontalMargin)
        #expect(origin.y == secondScreen.maxY - 100 + ScrollPillPlacement.gap)
    }
}
