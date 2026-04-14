import SwiftUI

// MARK: - EventDomain

enum EventDomain: String, Hashable {
    case calendar, commute, email, health

    var color: Color {
        switch self {
        case .calendar: return Color(hex: "4F8EF7")
        case .commute:  return Color(hex: "F5A623")
        case .email:    return Color(hex: "34C759")
        case .health:   return Color(hex: "FF69A0")
        }
    }

    var label: String {
        rawValue.uppercased()
    }

    var category: String {
        switch self {
        case .commute:  return "TRAVEL"
        case .health:   return "HEALTH"
        case .calendar: return "INVITE"
        case .email:    return "EMAIL"
        }
    }
}

// MARK: - ActionLabel

enum ActionLabel: String, Hashable {
    case added, autoAdded, conflict, duplicate, skipped, pending

    var displayText: String {
        switch self {
        case .added:      return "Added"
        case .autoAdded:  return "Added by agent"
        case .conflict:   return "Conflict"
        case .duplicate:  return "Duplicate"
        case .skipped:    return "Skipped"
        case .pending:    return "Review"
        }
    }

    var color: Color {
        switch self {
        case .added:      return Color(hex: "34C759")
        case .autoAdded:  return Color(hex: "34C759")
        case .conflict:   return Color(hex: "F5A623")
        case .duplicate:  return Color.white.opacity(0.45)
        case .skipped:    return Color.white.opacity(0.20)
        case .pending:    return Color(hex: "4F8EF7")
        }
    }

    var isActionable: Bool {
        self == .conflict || self == .pending
    }
}

// MARK: - TrustMode

enum TrustMode {
    case untrusted, trusted
}

// MARK: - MockEvent

struct MockEvent: Identifiable, Hashable {
    let id: UUID
    let title: String
    let startTimeString: String
    let endTimeString: String?      // nil = no end time shown
    let dateString: String
    let location: String?
    let source: String              // "Gmail", "iMessage", "Google Calendar"
    let domain: EventDomain
    let actionLabel: ActionLabel
    let confidence: Double
    let description: String?        // event notes / body
    let attendees: [String]         // display names, e.g. ["Sara Kim", "You"]

    var timeDisplay: String {
        if let end = endTimeString {
            return "\(startTimeString) – \(end)"
        }
        return startTimeString
    }
}

// MARK: - MockConflict

struct MockConflict: Hashable {
    let incomingEvent: MockEvent
    let existingEvent: MockEvent
    let reasoning: String
    let fullReasoning: String
}

// MARK: - MockDecision

struct MockDecision: Identifiable, Hashable {
    let id: UUID
    let eventTitle: String
    let actionLabel: ActionLabel
    let domain: EventDomain
    let reasoning: String
    let timeAgo: String
    let dateSection: String
}

// MARK: - MockData

enum MockData {
    static let incomingEvents: [MockEvent] = [
        MockEvent(
            id: UUID(),
            title: "Sara's Birthday Party",
            startTimeString: "7:00 PM",
            endTimeString: "10:00 PM",
            dateString: "Sat, Mar 28",
            location: "The Rusty Knot, NYC",
            source: "Gmail",
            domain: .calendar,
            actionLabel: .conflict,
            confidence: 0.97,
            description: "Drinks + dancing, dress code casual",
            attendees: ["Sara Kim", "Mike Torres", "You"]
        ),
        MockEvent(
            id: UUID(),
            title: "Will's Rooftop Hang",
            startTimeString: "6:00 PM",
            endTimeString: nil,
            dateString: "Fri, Apr 4",
            location: nil,
            source: "Gmail",
            domain: .calendar,
            actionLabel: .pending,
            confidence: 0.72,
            description: nil,
            attendees: ["Will Park", "You"]
        ),
        MockEvent(
            id: UUID(),
            title: "JetBlue Flight B6 412",
            startTimeString: "8:45 AM",
            endTimeString: "10:30 AM",
            dateString: "Mon, Apr 7",
            location: "JFK → LAX",
            source: "Gmail",
            domain: .commute,
            actionLabel: .pending,
            confidence: 0.96,
            description: "Confirmation: XKQP72. Seat 14A. Check-in opens 24h before.",
            attendees: []
        ),
        MockEvent(
            id: UUID(),
            title: "Dentist Appointment",
            startTimeString: "7:30 PM",
            endTimeString: nil,
            dateString: "Sat, Mar 28",
            location: nil,
            source: "Gmail",
            domain: .health,
            actionLabel: .duplicate,
            confidence: 0.91,
            description: "Annual cleaning, bring insurance card",
            attendees: ["Dr. Kim"]
        ),
        MockEvent(
            id: UUID(),
            title: "Team Standup",
            startTimeString: "9:00 AM",
            endTimeString: "9:30 AM",
            dateString: "Today",
            location: nil,
            source: "Gmail",
            domain: .calendar,
            actionLabel: .pending,
            confidence: 0.99,
            description: "Daily sync — Zoom link in calendar",
            attendees: ["You", "+4 others"]
        )
    ]

    // The existing dentist event already on calendar
    static let existingDentist = MockEvent(
        id: UUID(),
        title: "Dentist Appointment",
        startTimeString: "7:30 PM",
        endTimeString: nil,
        dateString: "Sat, Mar 28",
        location: "Dr. Kim's Office, 123 Park Ave",
        source: "Google Calendar",
        domain: .health,
        actionLabel: .added,
        confidence: 1.0,
        description: "Annual cleaning, bring insurance card",
        attendees: ["Dr. Kim"]
    )

    static let sampleConflict = MockConflict(
        incomingEvent: incomingEvents[0], // Sara's Birthday Party
        existingEvent: existingDentist,
        reasoning: "Sara's birthday (social, close contact) conflicts with a dentist appointment. The dentist is easier to reschedule.",
        fullReasoning: "Sara's Birthday Party is a social event from a close contact, detected with high confidence from a Gmail invitation. It conflicts with an existing dentist appointment at 7:30 PM the same evening. Social commitments with close contacts typically carry higher priority than routine medical appointments that can be rescheduled. Recommend keeping Sara's party and rescheduling the dentist."
    )

    static let decisions: [MockDecision] = [
        MockDecision(
            id: UUID(),
            eventTitle: "Sara's Birthday Party",
            actionLabel: .added,
            domain: .calendar,
            reasoning: "Dentist easier to reschedule — you handled it",
            timeAgo: "2h ago",
            dateSection: "Mar 24"
        ),
        MockDecision(
            id: UUID(),
            eventTitle: "Will's Rooftop Hang",
            actionLabel: .added,
            domain: .calendar,
            reasoning: "No conflict found. Added automatically.",
            timeAgo: "4h ago",
            dateSection: "Mar 24"
        ),
        MockDecision(
            id: UUID(),
            eventTitle: "Dentist Appointment",
            actionLabel: .duplicate,
            domain: .health,
            reasoning: "Same event already exists on your calendar. Skipped.",
            timeAgo: "5h ago",
            dateSection: "Mar 24"
        ),
        MockDecision(
            id: UUID(),
            eventTitle: "Team Standup",
            actionLabel: .added,
            domain: .calendar,
            reasoning: "Recurring work event, no conflicts found.",
            timeAgo: "Yesterday",
            dateSection: "Mar 23"
        )
    ]
}
