import SwiftUI

struct COSReasoningCard: View {
    @Binding var orbState: OrbState
    let summary: String
    var fullReasoning: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(orbState.coreColor)
                    .frame(width: 8, height: 8)
                    .shadow(color: orbState.glowColor.opacity(0.8), radius: 4)
                    .animation(.easeInOut(duration: 0.3), value: orbState)

                Text("CHIEF OF STAFF")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .kerning(0.8)
                    .foregroundStyle(Color.secondaryText)

                Spacer()

                Text(orbState.statusLabel)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .kerning(0.5)
                    .foregroundStyle(Color.tertiaryText)
                    .animation(.easeInOut(duration: 0.15), value: orbState)
            }

            Text(fullReasoning.isEmpty ? summary : fullReasoning)
                .font(.system(size: 14))
                .foregroundStyle(Color.white.opacity(0.80))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .cosCardStyle()
    }
}

// MARK: - Preview

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()
        VStack(spacing: 16) {
            COSReasoningCard(
                orbState: .constant(.thinking),
                summary: "Sara's birthday (social, close contact) conflicts with a dentist appointment. The dentist is easier to reschedule.",
                fullReasoning: "Sara's Birthday Party is a social event from a close contact, detected with high confidence from a Gmail invitation. It conflicts with an existing dentist appointment at 7:30 PM the same evening. Social commitments with close contacts typically carry higher priority than routine medical appointments that can be rescheduled."
            )
            COSReasoningCard(
                orbState: .constant(.idle),
                summary: "No conflict found. Added Will's Rooftop Hang automatically."
            )
        }
        .padding()
    }
}
