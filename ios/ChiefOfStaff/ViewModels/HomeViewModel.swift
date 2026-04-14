import SwiftUI
import Functions
import Realtime

@MainActor
class HomeViewModel: ObservableObject {
    @Published var conflictEvents: [MockEvent] = []
    @Published var pendingEvents: [MockEvent] = []
    @Published var duplicateEvents: [MockEvent] = []
    @Published var isLoading = false
    @Published var trustMode: Bool = false

    private var userTimezone: TimeZone = .current
    private var cosMap: [UUID: COSDecision] = [:]
    private var conflictInfoMap: [UUID: ConflictInfo] = [:]
    private var realtimeChannel: RealtimeChannelV2?
    private var pollingTask: Task<Void, Never>?

    // MARK: - Load

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            // Fetch user timezone from profile so all display times match their calendar
            if let userId = try? await supabase.auth.session.user.id {
                let profiles: [UserProfile] = try await supabase
                    .from("profiles")
                    .select("timezone, trust_mode")
                    .eq("id", value: userId.uuidString)
                    .execute()
                    .value
                if let profile = profiles.first {
                    if let tzString = profile.timezone,
                       let tz = TimeZone(identifier: tzString) {
                        userTimezone = tz
                    }
                    trustMode = profile.trustMode ?? false
                }
            }

            let parsed: [ParsedEvent] = try await supabase
                .from("parsed_events")
                .select()
                .in("status", values: ["pending_review", "conflict", "duplicate"])
                .order("created_at", ascending: false)
                .execute()
                .value

            let ids = parsed.map { $0.id.uuidString }

            if !ids.isEmpty {
                let decisions: [COSDecision] = try await supabase
                    .from("cos_decisions")
                    .select()
                    .in("source_entity_id", values: ids)
                    .execute()
                    .value
                cosMap = Dictionary(uniqueKeysWithValues: decisions.compactMap { d in
                    guard let id = d.sourceEntityId else { return nil }
                    return (id, d)
                })

                let conflictIds = parsed.filter { $0.status == "conflict" }.map { $0.id.uuidString }
                if !conflictIds.isEmpty {
                    let rows: [ConflictInfo] = try await supabase
                        .from("conflicts")
                        .select("parsed_event_id, conflicting_event_title, conflicting_event_start, conflicting_event_end")
                        .in("parsed_event_id", values: conflictIds)
                        .execute()
                        .value
                    conflictInfoMap = Dictionary(uniqueKeysWithValues: rows.map { ($0.parsedEventId, $0) })
                }
            }

            conflictEvents   = parsed.filter { $0.status == "conflict" }.map { toMockEvent($0) }
            pendingEvents    = parsed.filter { $0.status == "pending_review" }.map { toMockEvent($0) }
            duplicateEvents  = parsed.filter { $0.status == "duplicate" }.map { toMockEvent($0) }
        } catch is CancellationError {
            // view dismissed mid-load, safe to ignore
        } catch {
            print("HomeViewModel.load error: \(error)")
        }
    }

    // MARK: - Realtime + Polling

    func startRealtime() {
        // Tear down any stale channel before creating a fresh one
        if let old = realtimeChannel {
            Task { await old.unsubscribe() }
            realtimeChannel = nil
        }

        // Use a unique channel name so the server doesn't confuse it with a stale session
        let channel = supabase.channel("home-events-\(Int(Date().timeIntervalSince1970))")

        channel.onPostgresChange(AnyAction.self, schema: "public", table: "parsed_events") { [weak self] _ in
            Task { @MainActor [weak self] in await self?.load() }
        }

        realtimeChannel = channel
        Task { await channel.subscribe() }

        // Polling fallback: refresh every 20s in case WebSocket is silently dead
        startPolling()
    }

    private func startPolling() {
        pollingTask?.cancel()
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 20_000_000_000) // 20 seconds
                guard !Task.isCancelled else { return }
                await self?.load()
            }
        }
    }

    func stopRealtime() {
        pollingTask?.cancel()
        pollingTask = nil
        if let channel = realtimeChannel {
            Task { await channel.unsubscribe() }
        }
        realtimeChannel = nil
    }

    // MARK: - Actions

    func addEvent(_ event: MockEvent) async {
        do {
            let token = try await supabase.auth.session.accessToken
            try await supabase.functions.invoke(
                "add-to-calendar",
                options: .init(
                    headers: ["Authorization": "Bearer \(token)"],
                    body: ["parsed_event_id": event.id.uuidString]
                )
            )
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                pendingEvents.removeAll { $0.id == event.id }
                conflictEvents.removeAll { $0.id == event.id }
                duplicateEvents.removeAll { $0.id == event.id }
            }
        } catch let FunctionsError.httpError(code, data) {
            print("addEvent \(code): \(String(data: data, encoding: .utf8) ?? "?")")
        } catch {
            print("addEvent error: \(error)")
        }
    }

    func dismissEvent(_ event: MockEvent) async {
        do {
            let session = try await supabase.auth.session
            try await supabase.functions.invoke(
                "resolve-conflict",
                options: .init(
                    headers: ["Authorization": "Bearer \(session.accessToken)"],
                    body: ["parsed_event_id": event.id.uuidString]
                )
            )
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                pendingEvents.removeAll { $0.id == event.id }
                conflictEvents.removeAll { $0.id == event.id }
                duplicateEvents.removeAll { $0.id == event.id }
            }
        } catch let FunctionsError.httpError(code, data) {
            print("dismissEvent \(code): \(String(data: data, encoding: .utf8) ?? "?")")
        } catch {
            print("dismissEvent error: \(error)")
        }
    }

    // MARK: - Trust Mode

    func setTrustMode(_ enabled: Bool) async {
        trustMode = enabled
        guard let userId = try? await supabase.auth.session.user.id else { return }
        try? await supabase
            .from("profiles")
            .update(["trust_mode": enabled])
            .eq("id", value: userId.uuidString)
            .execute()
    }

    // MARK: - CoS reasoning access

    func cosDecision(for event: MockEvent) -> COSDecision? {
        cosMap[event.id]
    }

    // MARK: - Conflict building

    func mockConflict(for event: MockEvent) -> MockConflict {
        let decision = cosMap[event.id]
        let reasoning = decision?.notificationMessage.isEmpty == false
            ? decision!.notificationMessage
            : "Conflict detected."
        let fullReasoning = decision?.reasoning.isEmpty == false
            ? decision!.reasoning
            : reasoning

        let existingEvent: MockEvent
        if let info = conflictInfoMap[event.id] {
            existingEvent = MockEvent(
                id: UUID(),
                title: info.conflictingEventTitle ?? "Existing event",
                startTimeString: info.conflictingEventStart.map { formatTime($0) } ?? "",
                endTimeString: info.conflictingEventEnd.map { formatTime($0) },
                dateString: info.conflictingEventStart.map { formatDate($0) } ?? "",
                location: nil,
                source: "Google Calendar",
                domain: .calendar,
                actionLabel: .added,
                confidence: 1.0,
                description: nil,
                attendees: []
            )
        } else {
            existingEvent = MockData.existingDentist
        }

        return MockConflict(
            incomingEvent: event,
            existingEvent: existingEvent,
            reasoning: reasoning,
            fullReasoning: fullReasoning
        )
    }

    // MARK: - Helpers

    private func toMockEvent(_ p: ParsedEvent) -> MockEvent {
        MockEvent(
            id: p.id,
            title: p.title,
            startTimeString: formatTime(p.dateStart),
            endTimeString: p.dateEnd.map { formatTime($0) },
            dateString: formatDate(p.dateStart),
            location: p.location,
            source: "Gmail",
            domain: .calendar,
            actionLabel: p.status == "conflict" ? .conflict : p.status == "duplicate" ? .duplicate : .pending,
            confidence: p.confidence,
            description: p.eventDescription,
            attendees: []
        )
    }

    private func parseDate(_ s: String) -> Date {
        var iso = s.replacingOccurrences(of: " ", with: "T")
        if iso.hasSuffix("+00") { iso += ":00" }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: iso) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: iso) ?? Date()
    }

    private func formatTime(_ s: String) -> String {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        f.timeZone = userTimezone
        return f.string(from: parseDate(s))
    }

    private func formatDate(_ s: String) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        f.timeZone = userTimezone
        return f.string(from: parseDate(s))
    }
}

// MARK: - UserProfile

private struct UserProfile: Codable {
    let timezone: String?
    let trustMode: Bool?

    enum CodingKeys: String, CodingKey {
        case timezone
        case trustMode = "trust_mode"
    }
}

// MARK: - ConflictInfo

private struct ConflictInfo: Codable {
    let parsedEventId: UUID
    let conflictingEventTitle: String?
    let conflictingEventStart: String?
    let conflictingEventEnd: String?

    enum CodingKeys: String, CodingKey {
        case parsedEventId = "parsed_event_id"
        case conflictingEventTitle = "conflicting_event_title"
        case conflictingEventStart = "conflicting_event_start"
        case conflictingEventEnd = "conflicting_event_end"
    }
}
