import Foundation

public enum Agent: String, Codable, Sendable {
    case claude, codex, antigravity

    /// The app's name, as the user knows it.
    public var appName: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .antigravity: "Antigravity"
        }
    }
}

/// Identifies one agent conversation. Claude uses the Desktop `local_…` id, Codex the thread uuid,
/// Antigravity the conversation (cascade) uuid.
public struct ConversationID: Hashable, Codable, Sendable {
    public let agent: Agent
    public let id: String
    public init(agent: Agent, id: String) {
        self.agent = agent
        self.id = id
    }
}

public enum ConversationState: Equatable, Sendable {
    case working, needsYou, done
}

public enum AgentSignal: Equatable, Sendable {
    /// working: a turn started. toolUse: the agent ran a command/edit (silent work).
    /// output: the agent finished thinking or wrote text, so words are on screen for the user to read.
    /// activity: anything else the agent did.
    /// backgroundStarted / backgroundFinished: a background agent (by its id) the thread launched, and its end.
    case working, needsYou, done, activity, toolUse, output
    case backgroundStarted(String), backgroundFinished(String)
}

public struct AgentEvent: Equatable, Sendable {
    public let conversation: ConversationID
    public let signal: AgentSignal
    public let at: Date
    public init(conversation: ConversationID, signal: AgentSignal, at: Date) {
        self.conversation = conversation
        self.signal = signal
        self.at = at
    }
}

public struct ConversationInfo: Equatable, Sendable {
    public var title: String
    public var folder: String?
    public init(title: String, folder: String? = nil) {
        self.title = title
        self.folder = folder
    }
}

public struct Conversation: Equatable, Sendable {
    public let id: ConversationID
    public var state: ConversationState
    public var since: Date
    public var info: ConversationInfo?
    /// Latest command/edit in this turn.
    public var lastToolAt: Date?
    /// Latest thinking/text block in this turn (the user has something to read).
    public var lastOutputAt: Date?

    /// The agent is writing to the user: its latest visible output came after its latest command.
    public var isWriting: Bool {
        guard let output = lastOutputAt else { return false }
        return lastToolAt.map { output > $0 } ?? true
    }
}

extension Conversation {
    /// Title for banners and the queue strip: the conversation title, else the folder name, else the app name.
    public var displayTitle: String {
        if let title = info?.title, !title.isEmpty { return title }
        if let folder = info?.folder, !folder.isEmpty {
            let name = URL(fileURLWithPath: folder).lastPathComponent
            if !name.isEmpty, name != "/" { return name }
        }
        return id.agent.appName
    }
}
