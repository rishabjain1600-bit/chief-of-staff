import Foundation

struct ParsedEvent: Codable, Identifiable {
    let id: UUID
    let title: String
    let dateStart: String
    let dateEnd: String?
    let location: String?
    let eventDescription: String?
    let confidence: Double
    let status: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case dateStart = "date_start"
        case dateEnd = "date_end"
        case location
        case eventDescription = "description"
        case confidence
        case status
        case createdAt = "created_at"
    }
}
