import CoreGraphics

/// Click versus drag. A trackpad click often shifts the pointer a few points, so a drag must travel farther before it cancels the click.
enum MapPointerDrag {
    /// Mouse click slop, in view points. A real mouse click rarely moves this far.
    static let mouseThreshold: CGFloat = 6
    /// Trackpad click slop, in view points. Small finger drift during a click stays a click.
    static let trackpadThreshold: CGFloat = 20

    static func threshold(useTrackpad: Bool) -> CGFloat {
        useTrackpad ? trackpadThreshold : mouseThreshold
    }

    /// True when the pointer has moved far enough that the press is a drag, not a click.
    static func exceedsThreshold(distance: CGFloat, useTrackpad: Bool) -> Bool {
        distance > threshold(useTrackpad: useTrackpad)
    }

    /// A right click, including a trackpad two-finger click, clears the army only when it did not drag.
    static func rightClickClearsArmySelection(draggedPastThreshold: Bool) -> Bool {
        !draggedPastThreshold
    }
}
