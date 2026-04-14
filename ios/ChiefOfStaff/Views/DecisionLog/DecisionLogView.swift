import SwiftUI

struct DecisionLogView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = DecisionLogViewModel()
    @State private var selectedEntry: DecisionLogEntry? = nil

    private var groupedEntries: [(section: String, entries: [DecisionLogEntry])] {
        let sections = Dictionary(grouping: viewModel.entries, by: \.dateSection)
        return sections.map { (section: $0.key, entries: $0.value) }
            .sorted { a, b in
                let aDate = a.entries.first?.sortDate ?? .distantPast
                let bDate = b.entries.first?.sortDate ?? .distantPast
                return aDate > bDate
            }
    }

    var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                headerSection
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 24)

                if viewModel.isLoading {
                    Spacer()
                    ProgressView()
                        .frame(maxWidth: .infinity)
                    Spacer()
                } else if viewModel.entries.isEmpty {
                    emptyState
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                            ForEach(groupedEntries, id: \.section) { group in
                                Section {
                                    entryGroup(group.entries)
                                        .padding(.bottom, 24)
                                } header: {
                                    dateSectionHeader(group.section)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await viewModel.load() }
        .sheet(item: $selectedEntry) { entry in
            DecisionLogDetailView(entry: entry)
        }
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

            Text("Decision Log")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Color.primaryText)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        Text("No decisions yet · Monitoring your Gmail")
            .font(.system(size: 13, design: .monospaced))
            .foregroundStyle(Color.tertiaryText)
            .frame(maxWidth: .infinity)
            .padding(.top, 48)
    }

    // MARK: - Section header

    private func dateSectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .kerning(0.8)
            .foregroundStyle(Color.tertiaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
            .background(Color.appBackground)
    }

    // MARK: - Entry group

    private func entryGroup(_ entries: [DecisionLogEntry]) -> some View {
        LazyVStack(spacing: 10) {
            ForEach(entries) { entry in
                Button {
                    selectedEntry = entry
                } label: {
                    DecisionCard(entry: entry)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Decision Card

private struct DecisionCard: View {
    let entry: DecisionLogEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TypeBadge(text: entry.domain.label, color: entry.domain.color)
                Spacer()
                ActionBadge(label: entry.actionLabel)
            }

            Text(entry.eventTitle)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.primaryText)
                .lineLimit(1)

            Text(entry.reasoning)
                .font(.system(size: 12))
                .foregroundStyle(Color.secondaryText)
                .lineLimit(2)
                .lineSpacing(2)

            HStack {
                Spacer()
                Text(entry.timeAgo)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .kerning(0.5)
                    .foregroundStyle(Color.tertiaryText)
            }
        }
        .padding(14)
        .eventCardStyle(domain: entry.domain)
    }
}

// MARK: - Preview

#Preview {
    DecisionLogView()
        .preferredColorScheme(.dark)
}
