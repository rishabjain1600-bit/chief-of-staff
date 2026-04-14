import SwiftUI

struct HomeView: View {
    @StateObject private var viewModel = HomeViewModel()
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedConflict: MockConflict? = nil
    @State private var selectedDetected: MockEvent? = nil
    @State private var addedEventIDs: Set<UUID> = []
    @State private var showDecisionLog = false
    @State private var showSettings = false
    @State private var appearedSections: Set<String> = []
    @State private var animatedCards: Set<String> = []

    var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()
            ParticleView().ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    headerSection
                    trustModeCard
                    conflictsSection
                    detectedSection
                    duplicatesSection
                    emptyStateIfNeeded
                }
                .padding(.bottom, 40)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await viewModel.load()
            viewModel.startRealtime()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await viewModel.load() }
                viewModel.startRealtime()
            } else if phase == .background {
                viewModel.stopRealtime()
            }
        }
        .navigationDestination(item: $selectedConflict) { conflict in
            ConflictDetailView(
                conflict: conflict,
                onAdd: { await viewModel.addEvent(conflict.incomingEvent) },
                onSkip: { await viewModel.dismissEvent(conflict.incomingEvent) }
            )
        }
        .navigationDestination(item: $selectedDetected) { event in
            AddEventDetailView(
                event: event,
                cosDecision: viewModel.cosDecision(for: event),
                onAdd: { await viewModel.addEvent(event) },
                onSkip: { await viewModel.dismissEvent(event) }
            )
        }
        .navigationDestination(isPresented: $showDecisionLog) {
            DecisionLogView()
        }
        .navigationDestination(isPresented: $showSettings) {
            SettingsView()
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                TimelineView(.everyMinute) { context in
                    Text(greetingLine(for: context.date))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.primaryText)
                }
                Spacer()
                menuButton
            }

            statusPillsRow
        }
        .padding(.top, 8)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private var menuButton: some View {
        Menu {
            Button("Decision Log") { showDecisionLog = true }
            Button("Settings") { showSettings = true }
        } label: {
            Text("···")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.secondaryText)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
    }

    private var statusPillsRow: some View {
        HStack(spacing: 8) {
            statusPill("[ Gmail · watching ]")
            statusPill("[ Calendar · live ]")
            Spacer()
        }
    }

    private func statusPill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(Color.secondaryText)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.cardSurface)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.frostBorder, lineWidth: 0.5)
            )
    }

    private func greetingLine(for date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        let greeting: String
        switch hour {
        case 0..<12:  greeting = "Good morning"
        case 12..<17: greeting = "Good afternoon"
        default:      greeting = "Good evening"
        }
        return greeting
    }

    // MARK: - Trust Mode Card

    private var trustModeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                Circle()
                    .fill(viewModel.trustMode ? Color.accentAmber : Color.secondaryText.opacity(0.4))
                    .frame(width: 8, height: 8)
                    .shadow(color: viewModel.trustMode ? Color.accentAmber.opacity(0.6) : Color.clear, radius: 4)

                Text("Auto-add events")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.primaryText)

                Spacer()

                Toggle("", isOn: Binding(
                    get: { viewModel.trustMode },
                    set: { newValue in Task { await viewModel.setTrustMode(newValue) } }
                ))
                .tint(Color.accentAmber)
                .labelsHidden()
            }

            if viewModel.trustMode {
                VStack(alignment: .leading, spacing: 4) {
                    Text("New events are added to your calendar automatically.")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.actionAdded)
                    Text("Conflicts and duplicates are always flagged for your review.")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.secondaryText)
                    Text("Toggle off to approve each event manually.")
                        .font(.system(size: 11, design: .monospaced))
                        .kerning(0.3)
                        .foregroundStyle(Color.tertiaryText)
                        .padding(.top, 2)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Events need your approval before being added.")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.secondaryText)
                    Text("Turn on to let the agent handle clean events automatically.")
                        .font(.system(size: 11, design: .monospaced))
                        .kerning(0.3)
                        .foregroundStyle(Color.tertiaryText)
                        .padding(.top, 2)
                }
            }
        }
        .padding(16)
        .trustPromptCardStyle()
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }

    // MARK: - Section Header

    private func sectionHeader(_ title: String, key: String, delay: Double) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .kerning(0.8)
                .foregroundStyle(Color.tertiaryText)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 8)
        .opacity(appearedSections.contains(key) ? 1 : 0)
        .offset(x: appearedSections.contains(key) ? 0 : -12)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(delay)) {
                appearedSections.formUnion([key])
            }
        }
    }

    // MARK: - Conflicts Section

    @ViewBuilder
    private var conflictsSection: some View {
        if !viewModel.conflictEvents.isEmpty {
            sectionHeader("CONFLICTS", key: "conflicts", delay: 0.1)
            ForEach(viewModel.conflictEvents) { event in
                conflictCardRow(event: event)
            }
        }
    }

    private func conflictCardRow(event: MockEvent) -> some View {
        let cardKey = "conflict_\(event.id)"
        return EventCard(event: event, onTap: {
            selectedConflict = viewModel.mockConflict(for: event)
        })
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .opacity(animatedCards.contains(cardKey) ? 1 : 0)
        .offset(y: animatedCards.contains(cardKey) ? 0 : 16)
        .scaleEffect(animatedCards.contains(cardKey) ? 1 : 0.95)
        .onAppear { animateCard(id: cardKey, delay: 0.1) }
    }

    // MARK: - Detected Section

    @ViewBuilder
    private var detectedSection: some View {
        if !viewModel.pendingEvents.isEmpty {
            sectionHeader("DETECTED", key: "detected", delay: 0.2)
            ForEach(viewModel.pendingEvents) { event in
                detectedCardRow(event: event)
            }
        }
    }

    private func detectedCardRow(event: MockEvent) -> some View {
        let cardKey = "detected_\(event.id)"
        return EventCard(
            event: event,
            isAdded: addedEventIDs.contains(event.id),
            onTap: {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    addedEventIDs.formUnion([event.id])
                }
                Task { await viewModel.addEvent(event) }
            },
            onReview: { selectedDetected = event }
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .opacity(animatedCards.contains(cardKey) ? 1 : 0)
        .offset(y: animatedCards.contains(cardKey) ? 0 : 16)
        .scaleEffect(animatedCards.contains(cardKey) ? 1 : 0.95)
        .onAppear { animateCard(id: cardKey, delay: 0.2) }
    }

    // MARK: - Duplicates Section

    @ViewBuilder
    private var duplicatesSection: some View {
        if !viewModel.duplicateEvents.isEmpty {
            sectionHeader("DUPLICATES", key: "duplicates", delay: 0.3)
            ForEach(viewModel.duplicateEvents) { event in
                duplicateCardRow(event: event)
            }
        }
    }

    private func duplicateCardRow(event: MockEvent) -> some View {
        let cardKey = "duplicate_\(event.id)"
        return EventCard(
            event: event,
            onTap: { Task { await viewModel.dismissEvent(event) } },
            onReview: { selectedDetected = event }
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .opacity(animatedCards.contains(cardKey) ? 1 : 0)
        .offset(y: animatedCards.contains(cardKey) ? 0 : 16)
        .scaleEffect(animatedCards.contains(cardKey) ? 1 : 0.95)
        .onAppear { animateCard(id: cardKey, delay: 0.3) }
    }

    // MARK: - Empty State

    @ViewBuilder
    private var emptyStateIfNeeded: some View {
        if !viewModel.isLoading && viewModel.conflictEvents.isEmpty && viewModel.pendingEvents.isEmpty {
            Text("No pending events · Monitoring your Gmail")
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(Color.tertiaryText)
                .frame(maxWidth: .infinity)
                .padding(.top, 48)
        }
    }

    // MARK: - Animation Helper

    private func animateCard(id: String, delay: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                animatedCards.formUnion([id])
            }
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        HomeView()
    }
    .preferredColorScheme(.dark)
}
