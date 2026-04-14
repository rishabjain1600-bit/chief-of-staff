import SwiftUI

struct AddEventDetailView: View {
    let event: MockEvent
    var cosDecision: COSDecision? = nil
    var onAdd: (() async -> Void)? = nil
    var onSkip: (() async -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var didAdd = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.appBackground.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    backButton
                    sourceHeader
                    reasoningCard
                    eventDetailsGroup
                    Spacer().frame(height: 110)
                }
                .padding(.horizontal, 20)
            }

            bottomSection
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: - Back button

    private var backButton: some View {
        Button {
            dismiss()
        } label: {
            Text("← Back")
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.secondaryText)
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
    }

    // MARK: - Source header

    private var sourceHeader: some View {
        Text("[ Detected from \(event.source) ]")
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Color.accentAmber)
    }

    // MARK: - Reasoning card

    private var reasoningCard: some View {
        let summary = cosDecision?.notificationMessage.isEmpty == false
            ? cosDecision!.notificationMessage
            : "Found in your \(event.source). Looks like a real calendar event."
        let full = cosDecision?.reasoning.isEmpty == false
            ? cosDecision!.reasoning
            : summary
        return COSReasoningCard(
            orbState: .constant(.idle),
            summary: summary,
            fullReasoning: full
        )
    }

    // MARK: - Event details group (read-only)

    private var eventDetailsGroup: some View {
        VStack(spacing: 0) {
            detailRow(label: "TITLE", value: event.title)
            frostDivider
            detailRow(label: "DATE", value: event.dateString)
            frostDivider
            detailRow(label: "START", value: event.startTimeString)
            if let end = event.endTimeString {
                frostDivider
                detailRow(label: "END", value: end)
            }
            if let location = event.location {
                frostDivider
                detailRow(label: "LOCATION", value: location)
            }
            if !event.attendees.isEmpty {
                frostDivider
                detailRow(label: "ATTENDEES", value: event.attendees.joined(separator: ", "))
            }
            if let notes = event.description {
                frostDivider
                detailRow(label: "NOTES", value: notes)
            }
        }
        .settingsGroupStyle()
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .kerning(0.8)
                .foregroundStyle(Color.tertiaryText)
                .frame(width: 68, alignment: .leading)

            Text(value)
                .font(.system(size: 14))
                .foregroundStyle(Color.primaryText)
                .lineLimit(2)

            Spacer()
        }
        .frame(minHeight: 56)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var frostDivider: some View {
        Rectangle()
            .fill(Color.frostBorder)
            .frame(height: 0.5)
            .padding(.horizontal, 16)
    }

    // MARK: - Bottom section

    @ViewBuilder
    private var bottomSection: some View {
        if didAdd {
            confirmationBanner
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
            actionButtons
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private var actionButtons: some View {
        VStack(spacing: 10) {
            Button {
                Task {
                    await onAdd?()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                        didAdd = true
                    }
                }
            } label: {
                Text("Add to Calendar")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .pillButtonStyle(prominent: true)
            }
            .buttonStyle(.plain)

            Button {
                Task {
                    await onSkip?()
                    dismiss()
                }
            } label: {
                Text("Skip for now")
                    .font(.system(size: 15))
                    .pillButtonStyle(prominent: false)
            }
            .buttonStyle(.plain)
        }
    }

    private var confirmationBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.actionAdded)
                .font(.system(size: 20))

            VStack(alignment: .leading, spacing: 2) {
                Text("Added to Calendar")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.primaryText)
                Text(event.title)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.secondaryText)
                    .lineLimit(1)
            }

            Spacer()

            Button("Done") {
                dismiss()
            }
            .font(.system(size: 13, weight: .medium, design: .monospaced))
            .foregroundStyle(Color.accentAmber)
        }
        .padding(16)
        .background(Color.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color.actionAdded.opacity(0.25), lineWidth: 0.5)
        )
    }
}

// MARK: - Preview

#Preview {
    AddEventDetailView(event: MockData.incomingEvents[2])
        .preferredColorScheme(.dark)
}
