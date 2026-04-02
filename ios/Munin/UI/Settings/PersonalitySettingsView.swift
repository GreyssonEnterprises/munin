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

// MARK: - PersonalitySettingsView

/// Settings screen for viewing and editing the user's personality profile
/// and reviewing AI-learned personality traits.
struct PersonalitySettingsView: View {

    @Environment(AppState.self) private var appState

    @State private var profile: PersonalityProfile?
    @State private var traits: [Memory] = []
    @State private var isLoading = false
    @State private var userName: String = ""
    @State private var selectedUseCase: UseCase = .school
    @State private var selectedTone: TonePreference = .balanced
    @State private var isSaving = false
    @State private var saveMessage: String?

    var body: some View {
        List {
            profileSection
            traitSection
        }
        .navigationTitle("Personality")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadData() }
    }

    // MARK: - Sections

    private var profileSection: some View {
        Section {
            LabeledContent("Name (optional)") {
                TextField("What should I call you?", text: $userName)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("Your name or nickname")
            }

            Picker("Use Case", selection: $selectedUseCase) {
                ForEach(UseCase.allCases, id: \.self) { uc in
                    Text("\(uc.emoji) \(uc.displayName)").tag(uc)
                }
            }
            .accessibilityLabel("Primary use case")
            .accessibilityHint("Choose what you mainly use Munin for")

            Picker("Tone", selection: $selectedTone) {
                ForEach(TonePreference.allCases, id: \.self) { tone in
                    Text(tone.displayName).tag(tone)
                }
            }
            .accessibilityLabel("Communication tone")
            .accessibilityHint("Choose how formal or casual Munin should be")

            Button(action: saveProfile) {
                HStack {
                    if isSaving {
                        ProgressView().controlSize(.small)
                    }
                    Text(isSaving ? "Saving…" : "Save Changes")
                }
            }
            .disabled(isSaving)
            .accessibilityLabel("Save personality settings")

            if let message = saveMessage {
                Label(message, systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
                    .accessibilityLabel(message)
            }
        } header: {
            Text("Profile")
        } footer: {
            Text("These settings shape how Munin communicates with you.")
                .font(.caption)
        }
    }

    private var traitSection: some View {
        Section {
            if isLoading {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Loading traits…")
                        .foregroundStyle(.secondary)
                }
            } else if traits.isEmpty {
                Label("No traits learned yet.", systemImage: "brain")
                    .foregroundStyle(.secondary)
                    .font(.subheadline)
                    .accessibilityLabel("No personality traits learned yet")
            } else {
                ForEach(traits, id: \.id) { trait in
                    PersonalityTraitRow(trait: trait)
                }
                .onDelete(perform: deleteTraits)
            }
        } header: {
            Text("Learned Traits")
        } footer: {
            Text("Munin learns about you over time. Swipe left to delete any trait that isn't accurate.")
                .font(.caption)
        }
    }

    // MARK: - Data

    private func loadData() async {
        isLoading = true
        defer { isLoading = false }
        guard let store = appState.personalityProfileStore else { return }
        do {
            if let p = try await store.fetch() {
                profile = p
                userName = p.userName ?? ""
                selectedUseCase = p.useCase
                selectedTone = p.tonePreference
            }
            traits = try await appState.memoryStore.fetchByType(.personality)
        } catch {
            Log.ui.error("PersonalitySettingsView.loadData: \(error)")
            appState.errorMessage = "Failed to load personality data."
        }
    }

    private func saveProfile() {
        guard let store = appState.personalityProfileStore else { return }
        isSaving = true
        saveMessage = nil
        Task {
            defer { isSaving = false }
            do {
                let name = userName.trimmingCharacters(in: .whitespacesAndNewlines)
                if var existing = profile {
                    existing.userName = name.isEmpty ? nil : name
                    existing.primaryUseCase = selectedUseCase.rawValue
                    existing.tone = selectedTone.rawValue
                    existing.updatedAt = Int64(Date().timeIntervalSince1970)
                    try await store.update(existing)
                    profile = existing
                } else {
                    let newProfile = PersonalityProfile(
                        userName: name.isEmpty ? nil : name,
                        primaryUseCase: selectedUseCase,
                        tone: selectedTone
                    )
                    try await store.upsert(newProfile)
                    profile = newProfile
                }
                await MainActor.run { saveMessage = "Saved!" }
                await appState.refreshActiveProvider()
            } catch {
                Log.ui.error("PersonalitySettingsView.saveProfile: \(error)")
                appState.errorMessage = "Failed to save profile."
            }
        }
    }

    private func deleteTraits(at offsets: IndexSet) {
        let idsToDelete = offsets.map { traits[$0].id }
        Task {
            do {
                for id in idsToDelete {
                    _ = try await appState.memoryStore.delete(id)
                }
                traits = try await appState.memoryStore.fetchByType(.personality)
            } catch {
                Log.ui.error("PersonalitySettingsView.deleteTraits: \(error)")
                appState.errorMessage = "Failed to delete trait."
            }
        }
    }
}

// MARK: - PersonalityTraitRow

/// A single row displaying an AI-learned personality trait with a confidence indicator.
struct PersonalityTraitRow: View {

    let trait: Memory

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(trait.content)
                .font(.callout)
            HStack(spacing: 6) {
                if let category = traitCategory {
                    Text(category)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.12))
                        .clipShape(Capsule())
                        .accessibilityHidden(true)
                }
                if trait.isVault {
                    Label("Confirmed", systemImage: "checkmark.seal.fill")
                        .font(.caption2)
                        .foregroundStyle(.green)
                        .accessibilityLabel("Confirmed trait")
                } else {
                    Text(String(format: "%.0f%% confidence", trait.importance * 100))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(
                            String(format: "%.0f percent confidence", trait.importance * 100)
                        )
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var traitCategory: String? {
        guard
            let metadataStr = trait.metadata,
            let data = metadataStr.data(using: .utf8),
            let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let category = dict["category"] as? String
        else { return nil }
        return category
    }
}

// MARK: - Preview

#Preview {
    if let db = try? AppDatabase.inMemory() {
        NavigationStack {
            PersonalitySettingsView()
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
