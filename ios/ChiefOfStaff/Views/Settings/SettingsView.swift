import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var auth: AuthManager
    @State private var isTrusted = false

    var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 20) {
                    // Back + Title
                    headerSection
                        .padding(.horizontal, 24)
                        .padding(.top, 8)

                    // CONNECTIONS
                    connectionsSection

                    // TRUST MODE
                    trustModeSection

                    // VERSION footer
                    versionSection

                    Spacer().frame(height: 40)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: - Header

    private var headerSection: some View {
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

            Text("Settings")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Color.primaryText)
        }
    }

    // MARK: - Connections

    private var connectionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("CONNECTIONS")

            VStack(spacing: 0) {
                ConnectionRow(
                    icon: "calendar",
                    iconColor: Color.domainCalendar,
                    title: "Google Calendar",
                    statusText: "Connected",
                    isConnected: true
                )
                rowDivider
                ConnectionRow(
                    icon: "envelope",
                    iconColor: Color.domainEmail,
                    title: "Gmail",
                    statusText: "Connected",
                    isConnected: true
                )
            }
            .settingsGroupStyle()
            .padding(.horizontal, 20)
        }
    }

    // MARK: - Trust Mode

    private var trustModeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("TRUST MODE")

            VStack(spacing: 0) {
                HStack {
                    Text("Auto-add events")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.primaryText)
                    Spacer()
                    Toggle("", isOn: $isTrusted)
                        .tint(Color.accentAmber)
                        .labelsHidden()
                }
                .padding(.horizontal, 16)
                .frame(height: 52)

                rowDivider

                HStack {
                    Text(isTrusted ? "Handling automatically" : "Reviewing everything")
                        .font(.system(size: 12))
                        .foregroundStyle(isTrusted ? Color.actionAdded : Color.secondaryText)
                        .animation(.easeInOut(duration: 0.2), value: isTrusted)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .settingsGroupStyle()
            .padding(.horizontal, 20)
        }
    }

    // MARK: - Version

    private var versionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("ACCOUNT")

            VStack(spacing: 0) {
                HStack {
                    Text("Version")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.secondaryText)
                    Spacer()
                    Text("0.1 (mockup)")
                        .font(.system(size: 11, design: .monospaced))
                        .kerning(0.3)
                        .foregroundStyle(Color.tertiaryText)
                }
                .padding(.horizontal, 16)
                .frame(height: 44)

                rowDivider

                Button {
                    Task { await auth.signOut() }
                } label: {
                    HStack {
                        Text("Sign Out")
                            .font(.system(size: 15))
                            .foregroundStyle(Color.actionConflict)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                }
                .buttonStyle(.plain)
            }
            .settingsGroupStyle()
            .padding(.horizontal, 20)
        }
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .kerning(0.8)
            .foregroundStyle(Color.tertiaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Color.frostBorder)
            .frame(height: 0.5)
            .padding(.horizontal, 16)
    }
}

// MARK: - Connection Row

private struct ConnectionRow: View {
    let icon: String
    let iconColor: Color
    let title: String
    let statusText: String
    let isConnected: Bool

    var body: some View {
        HStack(spacing: 14) {
            // Icon container
            RoundedRectangle(cornerRadius: 10)
                .fill(iconColor.opacity(0.10))
                .frame(width: 36, height: 36)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .light))
                        .foregroundStyle(iconColor)
                )

            // Title
            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(Color.primaryText)

            Spacer()

            // Status indicator
            HStack(spacing: 6) {
                Circle()
                    .fill(isConnected ? Color.actionAdded : Color.tertiaryText)
                    .frame(width: 6, height: 6)
                    .shadow(
                        color: isConnected ? Color.actionAdded.opacity(0.6) : Color.clear,
                        radius: 3
                    )

                Text(statusText)
                    .font(.system(size: 11, design: .monospaced))
                    .kerning(0.2)
                    .foregroundStyle(isConnected ? Color.actionAdded : Color.tertiaryText)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
    }
}

// MARK: - Preview

#Preview {
    SettingsView()
        .preferredColorScheme(.dark)
}
