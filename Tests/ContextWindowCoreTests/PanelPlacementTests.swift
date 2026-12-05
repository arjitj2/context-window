import CoreGraphics
import Testing
@testable import ContextWindowCore

private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

@Test func pinnedSitsInItsCornerWithAMargin() {
    let size = CGSize(width: 360, height: 240)
    #expect(PanelPlacement.pinned(corner: "bottomLeft", size: size, in: screen) == CGRect(x: 16, y: 16, width: 360, height: 240))
    #expect(PanelPlacement.pinned(corner: "topRight", size: size, in: screen) == CGRect(x: 1064, y: 644, width: 360, height: 240))
}

@Test func draggedPanelGrowsFromTheEdgeNearestItsCorner() {
    let dragged = CGRect(x: 500, y: 300, width: 360, height: 240)
    // Bottom corner: the bottom edge stays, it grows upward.
    #expect(PanelPlacement.resized(dragged, toHeight: 350, corner: "bottomLeft", in: screen) == CGRect(x: 500, y: 300, width: 360, height: 350))
    // Top corner: the top edge stays, it grows downward.
    #expect(PanelPlacement.resized(dragged, toHeight: 350, corner: "topRight", in: screen) == CGRect(x: 500, y: 190, width: 360, height: 350))
}

@Test func draggedPanelIsKeptOnScreenWhenItGrows() {
    let nearTop = CGRect(x: 500, y: 640, width: 360, height: 240)
    #expect(PanelPlacement.resized(nearTop, toHeight: 350, corner: "bottomLeft", in: screen).maxY == 900)
    let nearBottom = CGRect(x: 500, y: 20, width: 360, height: 240)
    #expect(PanelPlacement.resized(nearBottom, toHeight: 350, corner: "topLeft", in: screen).minY == 0)
}

@Test func aPanelLeftWhereItWasPlacedStaysPinned() {
    let pinned = PanelPlacement.pinned(corner: "bottomRight", size: CGSize(width: 360, height: 240), in: screen)
    let next = PanelPlacement.frame(forHeight: 350, current: pinned, placedOrigin: pinned.origin, movedByUser: false,
                                    animating: false, corner: "bottomRight", in: screen)
    #expect(next.frame == PanelPlacement.pinned(corner: "bottomRight", size: CGSize(width: 360, height: 350), in: screen))
    #expect(!next.movedByUser)
}

@Test func aPanelFoundAwayFromWhereItWasPlacedWasDragged() {
    // Tab to Sudoku after a drag: the panel grows where it is instead of snapping back to its corner.
    let placed = PanelPlacement.pinned(corner: "bottomRight", size: CGSize(width: 360, height: 240), in: screen)
    let dragged = CGRect(x: 400, y: 300, width: 360, height: 240)
    let next = PanelPlacement.frame(forHeight: 350, current: dragged, placedOrigin: placed.origin, movedByUser: false,
                                    animating: false, corner: "bottomRight", in: screen)
    #expect(next.frame == CGRect(x: 400, y: 300, width: 360, height: 350))
    #expect(next.movedByUser)
    // And back from Sudoku: still where it was dragged.
    let back = PanelPlacement.frame(forHeight: 240, current: next.frame, placedOrigin: next.frame.origin, movedByUser: next.movedByUser,
                                    animating: false, corner: "bottomRight", in: screen)
    #expect(back.frame == dragged)
}

@Test func theSlideInAnimationIsNotADrag() {
    let placed = PanelPlacement.pinned(corner: "bottomRight", size: CGSize(width: 360, height: 240), in: screen)
    let midSlide = placed.offsetBy(dx: 200, dy: 0)
    let next = PanelPlacement.frame(forHeight: 350, current: midSlide, placedOrigin: placed.origin, movedByUser: false,
                                    animating: true, corner: "bottomRight", in: screen)
    #expect(!next.movedByUser)
}
