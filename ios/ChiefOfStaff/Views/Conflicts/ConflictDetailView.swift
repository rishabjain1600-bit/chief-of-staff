import SwiftUI

struct ConflictDetailView: View {
    let conflict: MockConflict
    var onAdd: (() async -> Void)? = nil
    var onSkip: (() async -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var cardOrbState: OrbState = .thinking
    @State private var didAdd = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.appBackground.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    // Back button
                    Button {
                        dismiss()
                    } label: {
                        Text("← Back")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .kerning(0.5)
                            .foregroundStyle(Color.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 8)

                    // CoS Reasoning Card
                    COSReasoningCard(
                        orbState: $cardOrbState,
                        summary: conflict.reasoning,
                        fullReasoning: conflict.fullReasoning
                    )

                    // Incoming event
                    sectionLabel("INCOMING")
                    EventCard(event: conflict.incomingEvent)

                    // Conflict divider
                    conflictDivider

                    // Existing event
                    sectionLabel("EXISTING")
                    ExistingEventCard(event: conflict.existingEvent)

                    // Bottom padding for action buttons
                    Spacer().frame(height: 110)
                }
                .padding(.horizontal, 20)
            }

            // Fixed bottom: action buttons or confirmation banner
            bottomSection
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                    cardOrbState = .idle
                }
            }
        }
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
                Text("Add \(conflict.incomingEvent.title)")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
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
                Text(conflict.incomingEvent.title)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.secondaryText)
                    .lineLimit(1)
                Text("You'll want to reschedule \(conflict.existingEvent.title).")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.tertiaryText)
                    .lineLimit(2)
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

    // MARK: - Helpers

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .kerning(0.8)
            .foregroundStyle(Color.tertiaryText)
    }

    private var conflictDivider: some View {
        HStack(spacing: 12) {
            Rectangle()
                .fill(Color.frostBorder)
                .frame(height: 0.5)

            Text("overlaps with")
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .kerning(0.5)
                .foregroundStyle(Color.tertiaryText)
                .fixedSize()

            Rectangle()
                .fill(Color.frostBorder)
                .frame(height: 0.5)
        }
    }
}

// MARK: - Preview

#Preview {
    ConflictDetailView(conflict: MockData.sampleConflict)
        .preferredColorScheme(.dark)
}
