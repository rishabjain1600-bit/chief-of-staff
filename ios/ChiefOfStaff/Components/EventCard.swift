import SwiftUI

// MARK: - EventCard (for incoming events)

struct EventCard: View {
    let event: MockEvent
    var isAdded: Bool = false
    var onTap: (() -> Void)? = nil
    var onReview: (() -> Void)? = nil

    @GestureState private var isPressed = false
    @State private var glowPulse = false

    // Detected cards use inline buttons — whole-card tap only for conflict
    private var isTappableCard: Bool {
        event.actionLabel == .conflict
    }

    var body: some View {
        content
            .eventCardStyle(domain: event.domain)
            .shadow(
                color: event.actionLabel == .conflict
                    ? Color.accentAmber.opacity(glowPulse ? 0.25 : 0.08)
                    : Color.clear,
                radius: glowPulse ? 12 : 4
            )
            .scaleEffect(isPressed ? 0.97 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
            .simultaneousGesture(
                isTappableCard
                    ? DragGesture(minimumDistance: 0)
                        .updating($isPressed) { _, state, _ in state = true }
                        .onEnded { _ in onTap?() }
                    : nil
            )
            .onAppear {
                if event.actionLabel == .conflict {
                    withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                        glowPulse = true
                    }
                }
            }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 8) {
            badgeRow
            titleRow
            timeRow
            locationRowIfNeeded
            descriptionRowIfNeeded
            attendeesRowIfNeeded
            tapHintRowIfNeeded
        }
        .padding(16)
    }

    // Row 1: Category badge LEFT · Action badge RIGHT
    private var badgeRow: some View {
        HStack {
            TypeBadge(text: event.domain.category, color: event.domain.color)
            Spacer()
            actionBadge
        }
    }

    @ViewBuilder
    private var actionBadge: some View {
        if event.actionLabel == .pending {
            if isAdded {
                TypeBadge(text: "ADDED", color: Color.actionAdded)
            } else {
                TypeBadge(text: "DETECTED", color: Color.secondaryText)
            }
        } else {
            TypeBadge(
                text: event.actionLabel.displayText.uppercased(),
                color: event.actionLabel.color
            )
        }
    }

    // Row 2: Title
    private var titleRow: some View {
        Text(event.title)
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .foregroundStyle(Color.primaryText)
            .lineLimit(2)
    }

    // Row 3: Time
    private var timeRow: some View {
        Text(event.timeDisplay)
            .font(.system(size: 13, design: .monospaced))
            .kerning(0.8)
            .foregroundStyle(Color.secondaryText)
    }

    // Row 4: Location (optional)
    @ViewBuilder
    private var locationRowIfNeeded: some View {
        if let location = event.location {
            HStack(spacing: 4) {
                Image(systemName: "mappin")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.tertiaryText)
                Text(location)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.tertiaryText)
                    .lineLimit(1)
            }
        }
    }

    // Row 5: Description (optional, hidden when added)
    @ViewBuilder
    private var descriptionRowIfNeeded: some View {
        if let desc = event.description, !isAdded {
            Text(desc)
                .font(.system(size: 12))
                .foregroundStyle(Color.tertiaryText)
                .lineLimit(2)
        }
    }

    // Row 6: Attendees (optional, hidden when added)
    @ViewBuilder
    private var attendeesRowIfNeeded: some View {
        if !event.attendees.isEmpty && !isAdded {
            HStack(spacing: 4) {
                Image(systemName: "person.2")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.tertiaryText)
                Text(event.attendees.joined(separator: ", "))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.tertiaryText)
                    .lineLimit(1)
            }
        }
    }

    // Row 7: Action row — two buttons for detected, tap hint for conflict/duplicate
    @ViewBuilder
    private var tapHintRowIfNeeded: some View {
        if !isAdded {
            switch event.actionLabel {
            case .conflict:
                Text("TAP TO RESOLVE →")
                    .font(.system(size: 10, design: .monospaced))
                    .kerning(0.8)
                    .foregroundStyle(Color.accentAmber)
            case .duplicate:
                duplicateActionRow
            case .pending:
                detectedActionRow
            default:
                EmptyView()
            }
        }
    }

    private var duplicateActionRow: some View {
        HStack(spacing: 0) {
            Button {
                onTap?()
            } label: {
                Text("Yes, duplicate")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.accentAmber)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                onReview?()
            } label: {
                Text("Not a duplicate →")
                    .font(.system(size: 11, design: .monospaced))
                    .kerning(0.5)
                    .foregroundStyle(Color.secondaryText)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 4)
    }

    private var detectedActionRow: some View {
        HStack(spacing: 0) {
            Button {
                onTap?()
            } label: {
                Text("Add to Calendar")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.accentAmber)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                onReview?()
            } label: {
                Text("Review →")
                    .font(.system(size: 11, design: .monospaced))
                    .kerning(0.5)
                    .foregroundStyle(Color.secondaryText)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 4)
    }
}

// MARK: - ExistingEventCard

struct ExistingEventCard: View {
    let event: MockEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TypeBadge(text: "ON YOUR CALENDAR", color: Color.secondaryText)

            Text(event.title)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.primaryText)
                .lineLimit(2)

            Text(event.timeDisplay)
                .font(.system(size: 13, design: .monospaced))
                .kerning(0.3)
                .foregroundStyle(Color.secondaryText)

            if let location = event.location {
                HStack(spacing: 4) {
                    Image(systemName: "mappin")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.tertiaryText)
                    Text(location)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.tertiaryText)
                        .lineLimit(1)
                }
            }
        }
        .padding(16)
        .background(Color.cardElevated)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(Color.frostBorderMed, lineWidth: 0.5)
        )
    }
}

// MARK: - Shared badge components

struct TypeBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .kerning(0.8)
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(color.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 5))
    }
}

struct ActionBadge: View {
    let label: ActionLabel

    var body: some View {
        Text(label.displayText.uppercased())
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .kerning(0.8)
            .foregroundStyle(label.color)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(label.color.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 5))
    }
}

// MARK: - Preview

#Preview {
    ZStack {
        Color.appBackground.ignoresSafeArea()
        VStack(spacing: 12) {
            EventCard(event: MockData.incomingEvents[0], onTap: {})
            EventCard(event: MockData.incomingEvents[1])
            EventCard(event: MockData.incomingEvents[3])
            ExistingEventCard(event: MockData.existingDentist)
        }
        .padding()
    }
}
