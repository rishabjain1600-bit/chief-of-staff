import SwiftUI

struct DuplicateDetailView: View {
    let event: MockEvent

    @Environment(\.dismiss) private var dismiss
    @State private var didConfirm = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.appBackground.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    backButton

                    COSReasoningCard(
                        orbState: .constant(.idle),
                        summary: "This event is already on your calendar. It was detected from \(event.source) and matches an existing entry.",
                        fullReasoning: "This event is already on your calendar. It was detected from \(event.source) and matches an existing entry. No action is required unless you want to add a separate copy."
                    )

                    incomingSection
                    sameAsDivider
                    existingSection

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

    // MARK: - Incoming section

    private var incomingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("INCOMING")
            EventCard(event: event)
        }
    }

    // MARK: - Same-as divider

    private var sameAsDivider: some View {
        HStack(spacing: 12) {
            Rectangle()
                .fill(Color.frostBorder)
                .frame(height: 0.5)
            Text("same as")
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .kerning(0.5)
                .foregroundStyle(Color.tertiaryText)
                .fixedSize()
            Rectangle()
                .fill(Color.frostBorder)
                .frame(height: 0.5)
        }
    }

    // MARK: - Existing section

    private var existingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("EXISTING")
            ExistingEventCard(event: MockData.existingDentist)
        }
    }

    // MARK: - Bottom section

    @ViewBuilder
    private var bottomSection: some View {
        if didConfirm {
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
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    didConfirm = true
                }
            } label: {
                Text("Keep Skipped")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .pillButtonStyle(prominent: true)
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    didConfirm = true
                }
            } label: {
                Text("Add Anyway")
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
                .font(.system(size: 16))

            Text("Got it. Keeping the existing event.")
                .font(.system(size: 14))
                .foregroundStyle(Color.secondaryText)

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
                .strokeBorder(Color.frostBorderMed, lineWidth: 0.5)
        )
    }

    // MARK: - Helpers

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .kerning(0.8)
            .foregroundStyle(Color.tertiaryText)
    }
}

// MARK: - Preview

#Preview {
    DuplicateDetailView(event: MockData.incomingEvents[3])
        .preferredColorScheme(.dark)
}
