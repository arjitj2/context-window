import CoreGraphics

/// Where the panel sits. It appears pinned to its screen corner; once you drag it, it stays where you put it
/// (growing and shrinking from the edge nearest its corner) until it hides, and appears pinned again next time.
public enum PanelPlacement {
    public static let margin: CGFloat = 16

    /// The frame pinned to `corner` ("topLeft", "topRight", "bottomLeft", "bottomRight") of `screen`.
    public static func pinned(corner: String, size: CGSize, in screen: CGRect) -> CGRect {
        let x = corner.hasSuffix("Left") ? screen.minX + margin : screen.maxX - size.width - margin
        let y = corner.hasPrefix("top") ? screen.maxY - size.height - margin : screen.minY + margin
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// A dragged panel's frame at a new height: the edge nearest its corner (top for top corners, bottom for
    /// bottom corners) stays put, then the frame is nudged back onto `screen` if it would run off it.
    public static func resized(_ frame: CGRect, toHeight height: CGFloat, corner: String, in screen: CGRect) -> CGRect {
        var y = corner.hasPrefix("top") ? frame.maxY - height : frame.minY
        y = min(max(y, screen.minY), screen.maxY - height)
        return CGRect(x: frame.minX, y: y, width: frame.width, height: height)
    }

    /// The frame for a new height, and whether the panel now counts as moved by the user.
    /// The panel remembers where it last put itself (`placedOrigin`); if it's somewhere else (and not mid
    /// slide-in), the user dragged it. That holds however the drag was delivered, even one still finishing.
    public static func frame(forHeight height: CGFloat, current: CGRect, placedOrigin: CGPoint?, movedByUser: Bool,
                             animating: Bool, corner: String, in screen: CGRect) -> (frame: CGRect, movedByUser: Bool) {
        var moved = movedByUser
        if !moved, !animating, let placed = placedOrigin, current.origin != placed { moved = true }
        let frame = moved ? resized(current, toHeight: height, corner: corner, in: screen)
                          : pinned(corner: corner, size: CGSize(width: current.width, height: height), in: screen)
        return (frame, moved)
    }
}
