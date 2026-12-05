import Foundation

/// The screen corner the panel appears in. Stored in config.json as its raw value; an unknown
/// string reads as bottomRight.
public enum Corner: String, CaseIterable, Codable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Corner(rawValue: raw) ?? .bottomRight
    }

    /// The picker's label, e.g. "Bottom right".
    public var title: String {
        switch self {
        case .topLeft: "Top left"
        case .topRight: "Top right"
        case .bottomLeft: "Bottom left"
        case .bottomRight: "Bottom right"
        }
    }
}
