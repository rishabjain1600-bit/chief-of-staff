import SwiftUI

@MainActor
class DecisionLogViewModel: ObservableObject {
    @Published var entries: [DecisionLogEntry] = []
    @Published var isLoading = false

    private var userTimezone: TimeZone = .current

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            if let userId = try? await supabase.auth.session.user.id {
                let profiles: [UserProfile] = try await supabase
                    .from("profiles")
                    .select("timezone")
                    .eq("id", value: userId.uuidString)
                    .execute()
                    .value
                if let tzString = profiles.first?.timezone,
                   let tz = TimeZone(identifier: tzString) {
                    userTimezone = tz
                }
            }

            let decisions: [COSDecision] = try await supabase
                .from("cos_decisions")
                .select()
                .order("created_at", ascending: false)
                .limit(100)
                .execute()
                .value

            // Batch-fetch titles from parsed_events
            let eventIds = decisions.compactMap { $0.sourceEntityId?.uuidString }
            var titleMap: [UUID: String] = [:]
            if !eventIds.isEmpty {
                let events: [EventTitle] = try await supabase
                    .from("parsed_events")
                    .select("id, title")
                    .in("id", values: eventIds)
                    .execute()
                    .value
                for e in events { titleMap[e.id] = e.title }
            }

            entries = decisions.map { d in
                let title = d.sourceEntityId.flatMap { titleMap[$0] } ?? d.notificationMessage
                let action: ActionLabel = {
                    switch d.userAction {
                    case "added":      return .added
                    case "auto_added": return .autoAdded
                    case "dismissed":  return .skipped
                    default:           return .pending
                    }
                }()
                let timestamp = d.userActedAt ?? d.createdAt ?? ""
                return DecisionLogEntry(
                    id: d.id,
                    eventTitle: title,
                    actionLabel: action,
                    domain: .calendar,
                    reasoning: d.reasoning,
                    notificationMessage: d.notificationMessage,
                    signalType: d.signalType,
                    dateSection: formatDateSection(timestamp),
                    timeAgo: formatTimeAgo(timestamp),
                    sortDate: parseDate(timestamp)
                )
            }
        } catch {
            print("DecisionLogViewModel.load error: \(error)")
        }
    }

    // MARK: - Helpers

    private func parseDate(_ s: String) -> Date {
        var iso = s.replacingOccurrences(of: " ", with: "T")
        if iso.hasSuffix("+00") { iso += ":00" }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: iso) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: iso) ?? Date()
    }

    private func formatDateSection(_ s: String) -> String {
        guard !s.isEmpty else { return "Unknown" }
        let date = parseDate(s)
        var cal = Calendar.current
        cal.timeZone = userTimezone
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        f.timeZone = userTimezone
        return f.string(from: date)
    }

    private func formatTimeAgo(_ s: String) -> String {
        guard !s.isEmpty else { return "" }
        let date = parseDate(s)
        let diff = Date().timeIntervalSince(date)
        if diff < 60 { return "Just now" }
        if diff < 3600 { return "\(Int(diff / 60))m ago" }
        if diff < 86400 { return "\(Int(diff / 3600))h ago" }
        return "\(Int(diff / 86400))d ago"
    }
}

// MARK: - UserProfile

private struct UserProfile: Codable {
    let timezone: String?
}

// MARK: - EventTitle

private struct EventTitle: Codable, Identifiable {
    let id: UUID
    let title: String
}

// MARK: - DecisionLogEntry

struct DecisionLogEntry: Identifiable, Hashable {
    let id: UUID
    let eventTitle: String
    let actionLabel: ActionLabel
    let domain: EventDomain
    let reasoning: String
    let notificationMessage: String
    let signalType: String
    let dateSection: String
    let timeAgo: String
    let sortDate: Date
}
