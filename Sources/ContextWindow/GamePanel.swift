import AppKit
import ContextWindowCore

/// Floating, non-activating panel. It's shown with orderFrontRegardless (never key on its own)
/// and only becomes key when FocusHandoff asks, so the user's editor keeps the keyboard.
final class GamePanel: NSPanel {
    static let width: CGFloat = 360
    /// Header + game area + the game's keys line for most arcade games (Scribble Hop and the board games are taller: `GameView.gameAreaHeight`).
    /// The status list's height is added on top of this.
    static let gameHeight: CGFloat = 182
    /// How dark the tint over the see-through background is.
    static let tintAlpha: CGFloat = 0.4
    private(set) var height: CGFloat = gameHeight + 61
    /// Where it appears. A change applies the next time the panel appears.
    var corner: Corner
    /// The corner it's showing in now (the one it slid in from), so a change while it's up moves nothing.
    private var shownCorner: Corner
    /// The user dragged the panel since it last appeared: it stays where they put it until it hides.
    private var movedByUser = false
    /// Where the panel last put itself (a frame anywhere else means the user moved it).
    private var placedOrigin: NSPoint?
    /// The slide-in animation is running (its frames aren't a drag).
    private var slidingIn = false

    init(corner: Corner) {
        self.corner = corner
        self.shownCorner = corner
        super.init(contentRect: NSRect(origin: .zero, size: NSSize(width: Self.width, height: height)),
                   styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        appearance = NSAppearance(named: .darkAqua)  // the HUD is always dark; keep text colors consistent
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false

        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 14
        background.layer?.masksToBounds = true
        // The blur takes on the brightness of what's behind it, so over a light window it turns pale and the
        // white text washes out. A dark tint over the blur keeps the panel dark over any background.
        let tint = NSView(frame: background.bounds)
        tint.autoresizingMask = [.width, .height]
        tint.wantsLayer = true
        tint.layer?.backgroundColor = NSColor.black.withAlphaComponent(Self.tintAlpha).cgColor
        background.addSubview(tint)
        contentView = background
    }

    override var canBecomeKey: Bool { true }

    /// Whether the panel had the keyboard when the current mouse-down arrived. AppKit makes the panel key while
    /// handling that click, before the view sees it, so the view can't ask `isKeyWindow` itself.
    private(set) var hadKeyboardAtMouseDown = false

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown: hadKeyboardAtMouseDown = isKeyWindow
        default: break
        }
        super.sendEvent(event)
    }

    /// Grows or shrinks the panel to fit its content, keeping it pinned to its corner.
    /// `gameArea` is the header + game height (0 in glance mode); `listHeight` is the status list's.
    func setHeights(gameArea: CGFloat, listHeight: CGFloat) {
        let newHeight = gameArea + listHeight
        guard newHeight != height else { return }
        height = newHeight
        guard isVisible, let screen = (self.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        let next = PanelPlacement.frame(forHeight: height, current: frame, placedOrigin: placedOrigin, movedByUser: movedByUser,
                                        animating: slidingIn, corner: shownCorner.rawValue, in: screen)
        movedByUser = next.movedByUser
        setFrame(next.frame, display: true, animate: false)
        placedOrigin = next.frame.origin
    }

    /// Moves the panel with the mouse from a click on a spot that doesn't handle clicks itself.
    /// It stays where it's dropped until it hides; it appears in its corner again next time.
    func drag(with event: NSEvent) {
        performDrag(with: event)   // may still be finishing when this returns; setHeights notices the move
    }
    override var canBecomeMain: Bool { false }

    private var targetFrame: NSRect? {
        guard let screen = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return nil }
        return PanelPlacement.pinned(corner: corner.rawValue, size: NSSize(width: Self.width, height: height), in: screen)
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    func slideIn() {
        guard !isVisible, let target = targetFrame else { return }  // no screen (display reconfiguring): skip
        movedByUser = false
        shownCorner = corner
        placedOrigin = target.origin
        slidingIn = true
        let offset: CGFloat = corner.rawValue.hasSuffix("Left") ? -(Self.width + 32) : (Self.width + 32)
        setFrame(reduceMotion ? target : target.offsetBy(dx: offset, dy: 0), display: false)
        alphaValue = reduceMotion ? 0 : 1
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().setFrame(target, display: true)
            animator().alphaValue = 1
        }, completionHandler: { [weak self] in
            self?.slidingIn = false
        })
    }

    func slideOut() {
        guard isVisible else { return }
        let offset: CGFloat = shownCorner.rawValue.hasSuffix("Left") ? -(Self.width + 32) : (Self.width + 32)
        let reduce = reduceMotion
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            if reduce { animator().alphaValue = 0 } else { animator().setFrame(frame.offsetBy(dx: offset, dy: 0), display: true) }
        }, completionHandler: { [weak self] in
            self?.orderOut(nil)
            self?.alphaValue = 1
        })
    }
}
