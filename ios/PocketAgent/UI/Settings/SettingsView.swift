// Copyright 2026 Munin Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import SwiftUI
import os

/// Application settings screen with provider management and app info.
///
/// Presents two sections:
/// - **AI Providers**: lists configured providers; allows adding and editing.
/// - **About**: shows the app version and build number.
struct SettingsView: View {

    @Environment(AppState.self) private var appState

    @State private var providers: [Provider] = []
    @State private var isLoadingProviders: Bool = false
    @State private var showAddProvider: Bool = false

    var body: some View {
        List {
            providersSection
            scheduledTasksSection
            personalitySection
            voiceSection
            storageSection
            privacySection
            aboutSection
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .toolbar { toolbarContent }
        .task { await loadProviders() }
        .sheet(isPresented: $showAddProvider) {
            NavigationStack {
                ProviderSetupView()
                    .environment(appState)
            }
            .onDisappear { Task { await loadProviders() } }
        }
    }

    // MARK: - Sections

    private var providersSection: some View {
        Section {
            if isLoadingProviders && providers.isEmpty {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Loading providers…")
                        .foregroundStyle(.secondary)
                }
            } else if providers.isEmpty {
                Label("No providers configured", systemImage: "brain")
                    .foregroundStyle(.secondary)
                    .font(.subheadline)
            } else {
                ForEach(providers, id: \.id) { provider in
                    NavigationLink {
                        ProviderSetupView(existingProvider: provider)
                            .environment(appState)
                            .onDisappear { Task { await loadProviders() } }
                    } label: {
                        ProviderRow(
                            provider: provider,
                            isActive: appState.activeProvider?.id == provider.id
                        )
                    }
                }
                .onDelete(perform: deleteProviders)
            }
        } header: {
            Text("AI Providers")
        } footer: {
            Text("API keys are stored securely in the iOS Keychain.")
                .font(.caption)
        }
    }

    private var scheduledTasksSection: some View {
        Section("Automation") {
            NavigationLink {
                ScheduledTasksView()
                    .environment(appState)
            } label: {
                Label("Scheduled Tasks", systemImage: "clock.badge")
            }

            NavigationLink {
                SpendingSettingsView()
                    .environment(appState)
            } label: {
                Label("Spending Limits", systemImage: "dollarsign.circle")
            }
        }
    }

    private var personalitySection: some View {
        Section("Personality") {
            NavigationLink {
                PersonalitySettingsView()
                    .environment(appState)
            } label: {
                Label("Personality & Style", systemImage: "person.crop.circle.badge.plus")
            }
            .accessibilityLabel("Personality and style settings")
            .accessibilityHint("Customize how Munin communicates with you")
        }
    }

    private var storageSection: some View {
        Section("Knowledge Storage") {
            NavigationLink {
                StorageSettingsView()
                    .environment(appState)
            } label: {
                Label("Storage Provider", systemImage: "externaldrive.badge.icloud")
            }
            .accessibilityLabel("Knowledge storage provider settings")
            .accessibilityHint("Choose where crystallized topics are stored")

            NavigationLink {
                CrystallizationSettingsView()
                    .environment(appState)
            } label: {
                Label("Crystallization", systemImage: "diamond.fill")
            }
            .accessibilityLabel("Crystallization settings")
            .accessibilityHint("Configure automatic topic synthesis from memories")

            NavigationLink {
                TopicBrowserView()
                    .environment(appState)
            } label: {
                Label("Topic Browser", systemImage: "books.vertical.fill")
            }
            .accessibilityLabel("Browse crystallized topics")
            .accessibilityHint("View and manage synthesized knowledge topics")
        }
    }

    private var voiceSection: some View {
        Section("Voice") {
            NavigationLink {
                VoiceSettingsView()
            } label: {
                Label("Voice Settings", systemImage: "mic.fill")
            }
            .accessibilityLabel("Voice settings")
        }
    }

    private var privacySection: some View {
        Section("Privacy") {
            NavigationLink {
                PermissionsSettingsView()
                    .environment(appState)
            } label: {
                Label("Permissions", systemImage: "hand.raised")
            }

            NavigationLink {
                AuditLogView()
                    .environment(appState)
            } label: {
                Label("Activity Log", systemImage: "list.clipboard")
            }

            NavigationLink {
                PrivacySettingsView()
                    .environment(appState)
            } label: {
                Label("Data & Privacy", systemImage: "hand.raised.fill")
            }
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("Version", value: appVersion)
            LabeledContent("Build", value: buildNumber)

            if let githubURL = URL(string: "https://github.com/GreyssonEnterprises/pocket-agent") {
                Link(destination: githubURL) {
                    Label("GitHub", systemImage: "link")
                }
            }

            if let reportURL = URL(string: "mailto:support@heymunin.app?subject=AI%20Content%20Report") {
                Link(destination: reportURL) {
                    Label("Report AI Issues", systemImage: "flag")
                }
                .accessibilityHint("Opens email to report problematic AI responses")
            }
        } header: {
            Text("About")
        } footer: {
            Text("You can also report individual AI responses by long-pressing any assistant message.")
                .font(.caption)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                showAddProvider = true
            } label: {
                Image(systemName: "plus")
                    .accessibilityLabel("Add provider")
            }
        }
    }

    // MARK: - Data

    private func loadProviders() async {
        isLoadingProviders = true
        defer { isLoadingProviders = false }
        do {
            providers = try await appState.providerStore.fetchAll()
        } catch {
            Log.ui.error("SettingsView.loadProviders: \(error)")
            appState.errorMessage = "Failed to load providers: \(error.localizedDescription)"
        }
    }

    private func deleteProviders(at offsets: IndexSet) {
        let idsToDelete = offsets.map { providers[$0].id }
        Task {
            do {
                for id in idsToDelete {
                    try await appState.providerStore.delete(id)
                }
                providers = try await appState.providerStore.fetchAll()
                await appState.refreshActiveProvider()
            } catch {
                Log.ui.error("SettingsView.deleteProviders: \(error)")
                appState.errorMessage = "Failed to delete provider: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Helpers

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
    }
}

// MARK: - ProviderRow

/// A single row showing a configured provider's name, type, and active state.
private struct ProviderRow: View {

    let provider: Provider
    let isActive: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "brain")
                .font(.title2)
                .foregroundStyle(isActive ? Color.white : Color.accentColor)
                .frame(width: 40, height: 40)
                .background(isActive ? Color.accentColor : Color.accentColor.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(provider.name)
                        .font(.headline)

                    if isActive {
                        Text("Active")
                            .font(.caption2)
                            .bold()
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                }

                if let model = provider.defaultModel {
                    Text(model)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityLabel("\(provider.name)\(isActive ? ", active" : "")")
    }
}

// MARK: - Preview

#Preview {
    if let db = try? AppDatabase.inMemory() {
        NavigationStack {
            SettingsView()
                .environment(AppState(
                    conversationStore: ConversationStore(dbQueue: db.dbQueue),
                    messageStore: MessageStore(dbQueue: db.dbQueue),
                    providerStore: ProviderStore(dbQueue: db.dbQueue),
                    providerHealthStore: ProviderHealthStore(dbQueue: db.dbQueue),
                    scheduledTaskStore: ScheduledTaskStore(dbQueue: db.dbQueue),
                    permissionStore: PermissionStore(dbQueue: db.dbQueue),
                    auditStore: AuditStore(dbQueue: db.dbQueue),
                    memoryStore: MemoryStore(dbQueue: db.dbQueue),
                    knowledgeGraphStore: KnowledgeGraphStore(dbQueue: db.dbQueue),
                    summaryStore: SummaryStore(dbQueue: db.dbQueue)
                ))
        }
    }
}
