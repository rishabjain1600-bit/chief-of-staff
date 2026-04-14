import Foundation

struct COSDecision: Codable, Identifiable {
    let id: UUID
    let signalType: String
    let sourceEntityId: UUID?
    let reasoning: String
    let notificationMessage: String
    let userAction: String?
    let userActedAt: String?
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case signalType = "signal_type"
        case sourceEntityId = "source_entity_id"
        case reasoning
        case notificationMessage = "notification_message"
        case userAction = "user_action"
        case userActedAt = "user_acted_at"
        case createdAt = "created_at"
    }
}
