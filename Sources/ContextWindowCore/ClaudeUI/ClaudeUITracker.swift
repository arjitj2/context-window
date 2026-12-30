import Foundation

/// Turns successive Claude UI states into agent events.
///
/// - Cloud threads (anything not `local_…`, which keep their hook events) get working / needs you / done
///   from sidebar status changes. "Running" must hold for `confirmDelay` before it counts: Claude briefly
///   shows "Running" on threads as they load, and those blips must not become fake finishes.
/// - Sidebar rows don't always expose the thread id, so the tracker learns title → id from the open thread
///   (header title + the id in Claude's log), once the pair has been seen twice in a row (the log can lag).
/// - The open thread (local or cloud) gets writing vs quiet-work signals.
/// - The open cloud thread's Stop button stands in for its sidebar row when there is none (the sidebar is
///   hidden, or its layout changed), so a turn seen on screen always ends.
/// - Side sessions (threads another thread started) get no events.
public final class ClaudeUITracker {
    public static let confirmDelay: TimeInterval = 3

    private struct Track {
        var status: ClaudeUIState.Status
        var runningSince: Date?
        var confirmed = false
    }

    private var tracks: [String: Track] = [:]
    private var idByTitle: [String: String] = [:]
    private var lastOpenPair: (title: String, id: String)?
    private enum Phase { case idle, quiet, writing }
    private var lastPhase: (thread: String, phase: Phase)?
    /// Keys tracked as cloud threads that turned out to be local (see `takeRetired`).
    private var retired: [String] = []

    /// A cloud thread's turn as its own screen shows it (a Stop button or a "… running" step).
    private struct OpenTurn {
        let since: Date
        var idleSince: Date?
    }
    private var openTurns: [String: OpenTurn] = [:]
    private var sideSessions: Set<String> = []

    public init() {}

    /// `localIDForTitle`: a local Code session with that title (from Claude's session records), so a sidebar row
    /// without an id that is really a local thread is left to its hooks instead of becoming a "cloud" entry.
    public func update(_ state: ClaudeUIState, focusedSession: String?, now: Date,
                       localIDForTitle: (String) -> String? = { _ in nil }) -> [(event: AgentEvent, info: ConversationInfo)] {
        var out: [(event: AgentEvent, info: ConversationInfo)] = []
        func emit(_ key: String, _ signal: AgentSignal, at: Date, title: String?) {
            out.append((AgentEvent(conversation: ConversationID(agent: .claude, id: key), signal: signal, at: at),
                        ConversationInfo(title: title ?? "")))
        }

        let focusedSession = focusedSession == StayCheck.noThread ? nil : focusedSession
        learnOpenThread(title: state.openTitle, focused: focusedSession)
        let openBefore = openKey(state, focusedSession: focusedSession)
        var openRow: ClaudeUIState.Status?

        for row in state.threads {
            let key = resolve(row, localIDForTitle: localIDForTitle)
            var thread = row
            // The sidebar stops saying "Running" when the main turn ends, even while a background agent it
            // started works on. In the open thread that shows as a "… running" step: still a wait.
            if key == openBefore, state.openStepRunning, [.idle, .unread].contains(thread.status) {
                thread = .init(key: row.key, title: row.title, status: .running)
            }
            guard !key.hasPrefix("local_") else {
                // A new local thread can reach the sidebar before its record has its title, and was tracked
                // as a cloud thread under its title until now: that entry is the same thread, seen twice.
                if key != thread.key, tracks.removeValue(forKey: thread.key) != nil { retired.append(thread.key) }
                continue
            }
            if thread.isSideSession {
                sideSessions.insert(key)
                continue
            }
            if key != thread.key, let byTitle = tracks.removeValue(forKey: thread.key) {
                // Tracked under its title until its id was learned: carry a running turn over to the id.
                retired.append(thread.key)
                if tracks[key] == nil, byTitle.status == .running {
                    tracks[key] = Track(status: .running, runningSince: byTitle.runningSince)
                }
            }
            if key == openBefore { openRow = thread.status }
            var track = tracks[key] ?? Track(status: .idle)
            let previous = tracks[key]?.status
            switch thread.status {
            case .running:
                if previous != .running {
                    track.runningSince = now
                    if previous == .needsInput, track.confirmed { emit(key, .activity, at: now, title: thread.title) }
                }
                if !track.confirmed, let since = track.runningSince, now.timeIntervalSince(since) >= Self.confirmDelay {
                    track.confirmed = true
                    emit(key, .working, at: since, title: thread.title)
                }
            case .needsInput:
                if previous != .needsInput {
                    track.confirmed = true
                    emit(key, .needsYou, at: now, title: thread.title)
                }
                openTurns[key] = nil
            case .idle, .unread:
                if track.confirmed {
                    emit(key, .done, at: now, title: thread.title)
                    openTurns[key] = nil
                }
                track.confirmed = false
                track.runningSince = nil
            }
            track.status = thread.status
            tracks[key] = track
        }

        let open = openKey(state, focusedSession: focusedSession)
        for key in openTurns.keys where key != open { openTurns[key]?.idleSince = nil }
        if let open, !sideSessions.contains(open) {
            // A "… running" step (thinking, a command, a tool) is quiet work even inside the streaming turn;
            // streaming with no step showing is text arriving for the user to read.
            let phase: Phase = state.openStepRunning ? .quiet
                : state.openStreaming ? .writing
                : state.openStopVisible ? .quiet : .idle
            if lastPhase?.thread != open || lastPhase?.phase != phase {
                if lastPhase?.thread == open {
                    if phase == .writing { emit(open, .output, at: now, title: state.openTitle) }
                    if phase == .quiet { emit(open, .toolUse, at: now, title: state.openTitle) }
                }
                lastPhase = (open, phase)
            }
            if !open.hasPrefix("local_"), let turn = followOpenTurn(open, state, row: openRow, now: now) {
                emit(open, turn.signal, at: turn.at, title: state.openTitle)
            }
        }
        return out
    }

    /// Follows the open cloud thread's turn on its own screen, for when its sidebar row can't. A row that says
    /// running or needs you decides instead. Starting and ending both have to hold for `confirmDelay`.
    /// Streaming text doesn't count: Claude can keep it marked as streaming well after the turn ends.
    private func followOpenTurn(_ key: String, _ state: ClaudeUIState, row: ClaudeUIState.Status?,
                                now: Date) -> (signal: AgentSignal, at: Date)? {
        if state.openStopVisible || state.openStepRunning {
            // With an idle row the button is only lagging behind it: that starts no turn.
            guard var turn = openTurns[key] ?? (row == nil || row == .running ? OpenTurn(since: now) : nil) else { return nil }
            turn.idleSince = nil
            openTurns[key] = turn
            guard row == nil, tracks[key]?.confirmed != true, now.timeIntervalSince(turn.since) >= Self.confirmDelay else { return nil }
            tracks[key] = Track(status: .running, runningSince: turn.since, confirmed: true)
            return (.working, turn.since)
        }
        guard var turn = openTurns[key] else { return nil }
        guard row != .running, row != .needsInput else {
            openTurns[key]?.idleSince = nil
            return nil
        }
        let idleSince = turn.idleSince ?? now
        turn.idleSince = idleSince
        openTurns[key] = turn
        guard now.timeIntervalSince(idleSince) >= Self.confirmDelay else { return nil }
        openTurns[key] = nil
        tracks[key] = Track(status: .idle)
        return (.done, idleSince)
    }

    /// Claude's log names the focused session even when the header title can't be read. Use it only for a
    /// thread already known by that id; an unknown cloud id would become a second, untitled row.
    private func openKey(_ state: ClaudeUIState, focusedSession: String?) -> String? {
        state.openTitle.flatMap { idByTitle[$0] } ?? focusedSession.flatMap { isKnown($0) ? $0 : nil }
    }

    /// Keys this tracker reported as cloud threads that are really local threads (their hooks report them).
    /// The caller removes those conversations. Each key is returned once.
    public func takeRetired() -> [String] {
        defer { retired = [] }
        return retired
    }

    private func learnOpenThread(title: String?, focused: String?) {
        guard let title, let focused else {
            lastOpenPair = nil
            return
        }
        if let last = lastOpenPair, last.title == title, last.id == focused { idByTitle[title] = focused }
        lastOpenPair = (title, focused)
    }

    /// A local session (its hooks name it) or a cloud thread already tracked under this id.
    private func isKnown(_ id: String) -> Bool {
        id.hasPrefix("local_") || tracks[id] != nil || idByTitle.values.contains(id)
    }

    private func resolve(_ thread: ClaudeUIState.Thread, localIDForTitle: (String) -> String?) -> String {
        if thread.key.hasPrefix("title:") { return idByTitle[thread.title] ?? localIDForTitle(thread.title) ?? thread.key }
        idByTitle[thread.title] = thread.key  // rows that expose their id teach us too
        return thread.key
    }
}
