import Foundation

/// What the panel is doing and why, one line at the top of the menu bar menu, so "why isn't it showing?"
/// is one click away. Worked out from the same rules that decide it (PopupPolicy, GlancePolicy).
public enum PanelReason: Equatable, Sendable {
    case playing, gameShowing, gameAboutToShow, gameWaitingForTyping, gameDismissed, gameNotWorkingHere
    case glanceShowing, glanceAboutToShow, glanceWaitingForTyping, glanceDismissed, glanceOff, glanceWaitingForReady
    case nothingGoingOn

    /// `holds`: for each working thread, why the game isn't showing for it (nil: nothing holds it back).
    public static func game(visible: Bool, playing: Bool, holds: [HoldReason?]) -> PanelReason {
        if playing { return .playing }
        if visible { return .gameShowing }
        let here = holds.filter { $0 != .onOtherThread }
        if here.isEmpty { return holds.isEmpty ? .nothingGoingOn : .gameNotWorkingHere }
        if here.contains(where: { $0 == nil || $0 == .tooSoon }) { return .gameAboutToShow }
        if here.contains(.userTyping) { return .gameWaitingForTyping }
        return .gameDismissed
    }

    public static func glance(visible: Bool, setting: GlanceSetting, dismissed: Bool, hasThreads: Bool,
                              hasReady: Bool, typing: Bool) -> PanelReason {
        if visible { return .glanceShowing }
        if !hasThreads { return .nothingGoingOn }
        if setting == .off { return .glanceOff }
        if dismissed { return .glanceDismissed }
        if setting == .whenReady, !hasReady { return .glanceWaitingForReady }
        if typing { return .glanceWaitingForTyping }
        return .glanceAboutToShow
    }

    public var text: String {
        switch self {
        case .playing: "Game: you're playing"
        case .gameShowing: "Game: up while this thread works"
        case .gameAboutToShow: "Game: about to appear"
        case .gameWaitingForTyping: "Game: appears once you stop typing"
        case .gameDismissed: "Game: hidden for this turn (Esc)"
        case .gameNotWorkingHere: "Game: appears when this thread is working"
        case .glanceShowing: "Glance: showing"
        case .glanceAboutToShow: "Glance: about to appear"
        case .glanceWaitingForTyping: "Glance: appears once you stop typing"
        case .glanceDismissed: "Glance: hidden until you switch apps or a thread finishes"
        case .glanceOff: "Glance: off in Settings"
        case .glanceWaitingForReady: "Glance: appears once a thread is done or needs you"
        case .nothingGoingOn: "Nothing working or ready"
        }
    }
}
