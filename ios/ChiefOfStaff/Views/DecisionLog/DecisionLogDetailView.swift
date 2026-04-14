import SwiftUI

struct DecisionLogDetailView: View {
    let entry: DecisionLogEntry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    headerRow
                    verdictSection
                    reasoningSection
                    metaSection
                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 24)
                .padding(.top, 28)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.appBackground)
    }

    // MARK: - Header

    private var headerRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TypeBadge(text: entry.domain.label, color: entry.domain.color)
                TypeBadge(text: signalTypeDisplay, color: Color.secondaryText)
                Spacer()
                ActionBadge(label: entry.actionLabel)
            }

            Text(entry.eventTitle)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(Color.primaryText)
        }
    }

    // MARK: - Verdict (notification message)

    private var verdictSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("VERDICT")
            Text(entry.notificationMessage.isEmpty ? "—" : entry.notificationMessage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.primaryText)
                .lineSpacing(3)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(entry.actionLabel.color.opacity(0.25), lineWidth: 0.75)
        )
    }

    // MARK: - Reasoning

    private var reasoningSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("REASONING")
            Text(entry.reasoning.isEmpty ? "No reasoning recorded." : entry.reasoning)
                .font(.system(size: 14))
                .foregroundStyle(Color.secondaryText)
                .lineSpacing(4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color.frostBorderMed, lineWidth: 0.5)
        )
    }

    // MARK: - Meta

    private var metaSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            metaRow(label: "DECISION", value: entry.actionLabel.displayText)
            metaRow(label: "RECEIVED", value: entry.dateSection + " · " + entry.timeAgo)
        }
    }

    private func metaRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .kerning(0.8)
                .foregroundStyle(Color.tertiaryText)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(.system(size: 13))
                .foregroundStyle(Color.secondaryText)
        }
    }

    // MARK: - Helpers

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .kerning(0.8)
            .foregroundStyle(Color.tertiaryText)
    }

    private var signalTypeDisplay: String {
        switch entry.signalType {
        case "new_event":         return "NEW"
        case "calendar_conflict": return "CONFLICT"
        case "duplicate":         return "DUPLICATE"
        case "needs_attention":   return "ATTENTION"
        default:                  return entry.signalType.uppercased()
        }
    }
}

// MARK: - Preview

#Preview {
    DecisionLogDetailView(entry: DecisionLogEntry(
        id: UUID(),
        eventTitle: "Dinner at Nobu",
        actionLabel: .added,
        domain: .calendar,
        reasoning: "New event detected from a restaurant confirmation email. No conflicts found in the surrounding time window.",
        notificationMessage: "Dinner at Nobu on Apr 3 at 8:00 PM — no conflicts.",
        signalType: "new_event",
        dateSection: "Today",
        timeAgo: "2h ago",
        sortDate: Date()
    ))
    .preferredColorScheme(.dark)
}
