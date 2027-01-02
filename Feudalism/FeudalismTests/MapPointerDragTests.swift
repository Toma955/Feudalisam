import CoreGraphics
import Testing
@testable import Feudalism

@Suite("MapPointerDrag")
struct MapPointerDragTests {

    @Test("trackpad click jitter stays a click")
    func trackpadJitterStaysClick() {
        #expect(MapPointerDrag.exceedsThreshold(distance: 0, useTrackpad: true) == false)
        #expect(MapPointerDrag.exceedsThreshold(distance: 6, useTrackpad: true) == false)
        #expect(MapPointerDrag.exceedsThreshold(distance: 8, useTrackpad: true) == false)
        #expect(MapPointerDrag.exceedsThreshold(distance: 20, useTrackpad: true) == false)
    }

    @Test("trackpad drag past the slop starts a drag")
    func trackpadClearDragStartsDrag() {
        #expect(MapPointerDrag.exceedsThreshold(distance: 20.1, useTrackpad: true))
        #expect(MapPointerDrag.threshold(useTrackpad: true) == 20)
    }

    @Test("mouse keeps the six-point click slop")
    func mouseKeepsSixPointSlop() {
        #expect(MapPointerDrag.exceedsThreshold(distance: 6, useTrackpad: false) == false)
        #expect(MapPointerDrag.exceedsThreshold(distance: 6.1, useTrackpad: false))
        #expect(MapPointerDrag.threshold(useTrackpad: false) == 6)
    }

    @Test("a right click without a drag clears the army selection")
    func rightClickWithoutDragClearsSelection() {
        #expect(MapPointerDrag.rightClickClearsArmySelection(draggedPastThreshold: false))
    }

    @Test("a right drag past the slop keeps the army selection")
    func rightDragKeepsSelection() {
        #expect(MapPointerDrag.rightClickClearsArmySelection(draggedPastThreshold: true) == false)
    }
}
