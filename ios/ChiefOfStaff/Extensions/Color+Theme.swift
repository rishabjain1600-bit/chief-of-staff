import SwiftUI

extension Color {
    // MARK: - Backgrounds (warm dark hierarchy)
    static let appBackground   = Color(hex: "0D0D0D")   // warm near-black
    static let cardSurface     = Color(hex: "1A1A1A")   // base cards
    static let cardElevated    = Color(hex: "222222")   // elevated cards

    // MARK: - Borders
    static let frostBorder     = Color.white.opacity(0.08)
    static let frostBorderMed  = Color.white.opacity(0.10)

    // MARK: - Text
    static let primaryText     = Color.white
    static let secondaryText   = Color.white.opacity(0.55)
    static let tertiaryText    = Color.white.opacity(0.25)

    // MARK: - Primary accent (amber orange)
    static let accentAmber     = Color(hex: "FF6B35")
    static let accentAmberSoft = Color(hex: "FF8C42")

    // MARK: - Domain accent colors
    static let domainCalendar  = Color(hex: "4F8EF7")
    static let domainCommute   = Color(hex: "FF8C42")
    static let domainEmail     = Color(hex: "34C759")
    static let domainHealth    = Color(hex: "FF69A0")

    // MARK: - Orb gradient colors
    static let orbOrange       = Color(hex: "FF6B35")
    static let orbPink         = Color(hex: "E040A0")
    static let orbPurple       = Color(hex: "7B5CF0")

    // MARK: - Legacy orb state colors (kept for COSReasoningCard compatibility)
    static let orbIdle         = Color(hex: "FF6B35")
    static let orbListening    = Color(hex: "4F8EF7")
    static let orbThinking     = Color(hex: "7B5CF0")
    static let orbResponding   = Color.white

    // MARK: - Action label colors
    static let actionAdded     = Color(hex: "34C759")
    static let actionConflict  = Color(hex: "FF6B35")
    static let actionDuplicate = Color.white.opacity(0.55)
    static let actionSkipped   = Color.white.opacity(0.25)
    static let actionPending   = Color.white.opacity(0.25)

    // MARK: - Hex initializer
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int = UInt64(0)
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red:     Double(r) / 255,
            green:   Double(g) / 255,
            blue:    Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
