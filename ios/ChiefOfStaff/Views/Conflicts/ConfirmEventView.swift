import SwiftUI

// Repurposed as EditEventView — accessible from MockupNavigator as a standalone preview
// Not currently reachable from ConflictDetailView (inline confirmation replaced this flow)
struct EditEventView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var title = "Sara's Birthday Party"
    @State private var dateTime = "Sat, Mar 28 · 7:00 – 10:00 PM"
    @State private var location = "The Rusty Knot, NYC"

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                // Back + Title
                VStack(alignment: .leading, spacing: 16) {
                    Button {
                        dismiss()
                    } label: {
                        Text("← Back")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .kerning(0.5)
                            .foregroundStyle(Color.secondaryText)
                    }
                    .buttonStyle(.plain)

                    Text("Edit Event")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.primaryText)
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 32)

                // Editable fields
                VStack(spacing: 0) {
                    editRow(label: "Title", value: $title, icon: "text.alignleft")
                    fieldDivider
                    editRow(label: "Date & Time", value: $dateTime, icon: "calendar")
                    fieldDivider
                    editRow(label: "Location", value: $location, icon: "mappin")
                }
                .settingsGroupStyle()
                .padding(.horizontal, 20)

                Spacer()

                // Save button
                Button {
                    dismiss()
                } label: {
                    Text("Save Changes")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .pillButtonStyle(prominent: true)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func editRow(label: String, value: Binding<String>, icon: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .light))
                .foregroundStyle(Color.tertiaryText)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .kerning(0.8)
                    .foregroundStyle(Color.tertiaryText)
                TextField("", text: value)
                    .font(.system(size: 15))
                    .foregroundStyle(Color.primaryText)
                    .tint(Color.domainCalendar)
            }

            Spacer()

            Image(systemName: "pencil")
                .font(.system(size: 11, weight: .light))
                .foregroundStyle(Color.tertiaryText)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var fieldDivider: some View {
        Rectangle()
            .fill(Color.frostBorder)
            .frame(height: 0.5)
            .padding(.horizontal, 16)
    }
}

// MARK: — Preview

#Preview {
    EditEventView()
        .preferredColorScheme(.dark)
}
