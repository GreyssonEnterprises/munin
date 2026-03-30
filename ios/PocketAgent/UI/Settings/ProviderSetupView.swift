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

// MARK: - ProviderSetupView

/// Screen for adding a new provider or editing an existing one.
///
/// On save the API key is written to the Keychain via ``Secrets`` and a
/// ``Provider`` record is upserted in the database.
struct ProviderSetupView: View {

    /// When non-nil, the view edits this existing provider instead of creating a new one.
    var existingProvider: Provider? = nil

    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    // MARK: Form State

    @State private var selectedType: ProviderType = .openai
    @State private var apiKey: String = ""
    @State private var selectedModel: String = ""

    // MARK: Async UI State

    @State private var isTesting: Bool = false
    @State private var testSucceeded: Bool? = nil

    @State private var isSaving: Bool = false
    @State private var saveError: String? = nil

    // MARK: - Body

    var body: some View {
        Form {
            providerSection
            apiKeySection
            modelSection
            testSection
        }
        .navigationTitle(existingProvider == nil ? "Add Provider" : "Edit Provider")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .onAppear(perform: populateFromExisting)
        .disabled(isSaving)
        .alert("Save Failed", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK") { saveError = nil }
        } message: {
            Text(saveError ?? "")
        }
    }

    // MARK: - Form Sections

    private var providerSection: some View {
        Section("Provider") {
            Picker("Type", selection: $selectedType) {
                ForEach(ProviderType.allCases, id: \.self) { type in
                    Text(type.displayName).tag(type)
                }
            }
            .onChange(of: selectedType) { _, newType in
                // Reset model when provider changes
                selectedModel = newType.defaultModel
                testSucceeded = nil
            }
        }
    }

    private var apiKeySection: some View {
        Section("API Key") {
            SecureField("Paste your API key here", text: $apiKey)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityLabel("API key input")
                .onChange(of: apiKey) { _, _ in
                    testSucceeded = nil
                }

            if apiKey.isEmpty {
                Label("An API key is required to save.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }

    private var modelSection: some View {
        Section("Default Model") {
            Picker("Model", selection: $selectedModel) {
                ForEach(selectedType.models, id: \.self) { model in
                    Text(model).tag(model)
                }
            }
        }
    }

    private var testSection: some View {
        Section {
            Button(action: runConnectionTest) {
                HStack {
                    if isTesting {
                        ProgressView()
                            .controlSize(.small)
                            .padding(.trailing, 4)
                        Text("Testing…")
                    } else {
                        Image(systemName: "network")
                        Text("Test Connection")
                    }
                    Spacer()
                    if let result = testSucceeded {
                        Image(systemName: result ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(result ? .green : .red)
                    }
                }
            }
            .disabled(apiKey.isEmpty || isTesting)
            .accessibilityLabel("Test connection to provider")
        } footer: {
            if let result = testSucceeded {
                Text(result ? "Connection successful." : "Connection failed. Check your API key.")
                    .foregroundStyle(result ? .green : .red)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: save) {
                if isSaving {
                    ProgressView().controlSize(.small)
                } else {
                    Text("Save").bold()
                }
            }
            .disabled(apiKey.isEmpty || isSaving)
            .accessibilityLabel("Save provider")
        }

        ToolbarItem(placement: .topBarLeading) {
            Button("Cancel") { dismiss() }
                .accessibilityLabel("Cancel")
        }
    }

    // MARK: - Actions

    private func populateFromExisting() {
        guard let existing = existingProvider else {
            selectedModel = ProviderType.openai.defaultModel
            return
        }
        selectedType = ProviderType(rawValue: existing.type) ?? .openai
        selectedModel = existing.defaultModel ?? selectedType.defaultModel

        // Load the stored API key back into the field for editing
        if let stored = try? Secrets.load(key: selectedType.keychainKey) {
            apiKey = stored
        }
    }

    private func runConnectionTest() {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isTesting = true
        testSucceeded = nil

        Task { @MainActor in
            defer { isTesting = false }
            do {
                let baseURL = selectedType.defaultBaseURL
                let llmProvider: any LLMProvider
                switch selectedType {
                case .openai:    llmProvider = OpenAIProvider(apiKey: trimmed, baseURL: baseURL)
                case .anthropic: llmProvider = AnthropicProvider(apiKey: trimmed, baseURL: baseURL)
                case .google:    llmProvider = GoogleProvider(apiKey: trimmed, baseURL: baseURL)
                }
                _ = try await llmProvider.listModels()
                testSucceeded = true
            } catch {
                testSucceeded = false
            }
        }
    }

    private func save() {
        guard !apiKey.isEmpty else { return }
        isSaving = true
        saveError = nil

        Task {
            do {
                // 1. Persist API key to Keychain
                try Secrets.save(key: selectedType.keychainKey, value: apiKey)

                // 2. Build the Provider record
                let provider = Provider(
                    id: existingProvider?.id ?? UUID().uuidString,
                    type: selectedType.rawValue,
                    name: selectedType.displayName,
                    defaultModel: selectedModel
                )

                // 3. Upsert into database
                try await appState.providerStore.upsert(provider)

                // 4. Refresh the active provider in AppState
                await appState.refreshActiveProvider()

                isSaving = false
                dismiss()
            } catch {
                saveError = error.localizedDescription
                isSaving = false
            }
        }
    }
}

// MARK: - Preview

#Preview {
    if let db = try? AppDatabase.inMemory() {
        NavigationStack {
            ProviderSetupView()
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
