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

// MARK: - SyncSettingsView

/// Settings screen for configuring cloud sync.
///
/// Allows users to enable/disable sync, select categories, set their
/// encryption passphrase, and trigger manual syncs.
struct SyncSettingsView: View {

    @Environment(AppState.self) private var appState

    @State private var isSyncEnabled = false
    @State private var syncConversations = false
    @State private var syncMemories = false
    @State private var syncKnowledgeGraph = false
    @State private var showPassphraseSheet = false
    @State private var hasPassphrase = false
    @State private var syncStatusText = "Disabled"
    @State private var isSyncing = false
    @State private var showResetConfirmation = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            masterToggleSection
            categoriesSection
            encryptionSection
            statusSection
        }
        .navigationTitle("Cloud Sync")
        .navigationBarTitleDisplayMode(.large)
        .task { await loadState() }
        .sheet(isPresented: $showPassphraseSheet) {
            PassphraseEntryView(
                onSubmit: { passphrase in
                    Task { await setPassphrase(passphrase) }
                }
            )
        }
        .confirmationDialog(
            "Reset Sync Data",
            isPresented: $showResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("Reset", role: .destructive) {
                Task { await resetSync() }
            }
        } message: {
            Text("This will delete all cloud sync data. Your local data will not be affected.")
        }
        .alert("Sync Error", isPresented: .init(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            if let error = errorMessage {
                Text(error)
            }
        }
    }

    // MARK: - Sections

    private var masterToggleSection: some View {
        Section {
            Toggle("Enable Cloud Sync", isOn: $isSyncEnabled)
                .disabled(!hasPassphrase)
                .onChange(of: isSyncEnabled) { _, newValue in
                    Task { await toggleSync(newValue) }
                }
                .accessibilityLabel("Enable cloud sync")
                .accessibilityHint(hasPassphrase ? "Toggle to sync data across devices" : "Set a passphrase first")
        } footer: {
            if !hasPassphrase {
                Text("Set an encryption passphrase below before enabling sync.")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else {
                Text("When enabled, your data is encrypted end-to-end before leaving this device.")
                    .font(.caption)
            }
        }
    }

    private var categoriesSection: some View {
        Section("Sync Categories") {
            Toggle("Conversations & Messages", isOn: $syncConversations)
                .disabled(!isSyncEnabled)
                .onChange(of: syncConversations) { _, newValue in
                    UserDefaults.standard.set(newValue, forKey: "cloud_sync_conversations")
                }
                .accessibilityLabel("Sync conversations and messages")

            Toggle("Memories", isOn: $syncMemories)
                .disabled(!isSyncEnabled)
                .onChange(of: syncMemories) { _, newValue in
                    UserDefaults.standard.set(newValue, forKey: "cloud_sync_memories")
                }
                .accessibilityLabel("Sync memories")

            Toggle("Knowledge Graph", isOn: $syncKnowledgeGraph)
                .disabled(!isSyncEnabled)
                .onChange(of: syncKnowledgeGraph) { _, newValue in
                    UserDefaults.standard.set(newValue, forKey: "cloud_sync_knowledge_graph")
                }
                .accessibilityLabel("Sync knowledge graph")
        }
    }

    private var encryptionSection: some View {
        Section {
            Button {
                showPassphraseSheet = true
            } label: {
                HStack {
                    Label(
                        hasPassphrase ? "Change Passphrase" : "Set Encryption Passphrase",
                        systemImage: "lock.shield"
                    )
                    Spacer()
                    if hasPassphrase {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }
            }
            .accessibilityLabel(hasPassphrase ? "Change encryption passphrase" : "Set encryption passphrase")
        } footer: {
            Text("Your passphrase encrypts all synced data. You'll need it on each new device. We cannot recover it if lost.")
                .font(.caption)
        }
    }

    private var statusSection: some View {
        Section("Status") {
            LabeledContent("Status", value: syncStatusText)
                .accessibilityLabel("Sync status: \(syncStatusText)")

            Button {
                Task { await syncNow() }
            } label: {
                HStack {
                    Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                    if isSyncing {
                        Spacer()
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
            .disabled(!isSyncEnabled || !hasPassphrase || isSyncing)
            .accessibilityLabel("Sync now")
            .accessibilityHint("Triggers an immediate full sync")

            Button(role: .destructive) {
                showResetConfirmation = true
            } label: {
                Label("Reset Sync Data", systemImage: "trash")
            }
            .disabled(!isSyncEnabled)
            .accessibilityLabel("Reset sync data")
            .accessibilityHint("Deletes all cloud data, keeps local data")
        }
    }

    // MARK: - Actions

    private func loadState() async {
        isSyncEnabled = UserDefaults.standard.bool(forKey: "cloud_sync_enabled")
        syncConversations = UserDefaults.standard.bool(forKey: "cloud_sync_conversations")
        syncMemories = UserDefaults.standard.bool(forKey: "cloud_sync_memories")
        syncKnowledgeGraph = UserDefaults.standard.bool(forKey: "cloud_sync_knowledge_graph")

        if let manager = appState.cloudSyncManager {
            hasPassphrase = await manager.hasPassphrase
            let status = await manager.syncStatus
            syncStatusText = status.displayText
        }
    }

    private func toggleSync(_ enabled: Bool) async {
        guard let manager = appState.cloudSyncManager else { return }
        await manager.setIsSyncEnabled(enabled)
        let status = await manager.syncStatus
        syncStatusText = status.displayText
    }

    private func setPassphrase(_ passphrase: String) async {
        guard let manager = appState.cloudSyncManager else { return }
        await manager.setPassphrase(passphrase)
        hasPassphrase = true
        showPassphraseSheet = false
    }

    private func syncNow() async {
        guard let manager = appState.cloudSyncManager else { return }
        isSyncing = true
        defer { isSyncing = false }

        do {
            try await manager.performFullSync()
            let status = await manager.syncStatus
            syncStatusText = status.displayText
        } catch {
            errorMessage = error.localizedDescription
            syncStatusText = "Error"
        }
    }

    private func resetSync() async {
        guard let manager = appState.cloudSyncManager else { return }
        do {
            try await manager.resetSyncData()
            let status = await manager.syncStatus
            syncStatusText = status.displayText
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - PassphraseEntryView

/// Modal sheet for entering the sync encryption passphrase.
private struct PassphraseEntryView: View {

    let onSubmit: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var passphrase = ""
    @State private var confirmation = ""
    @State private var showError = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Passphrase", text: $passphrase)
                        .textContentType(.newPassword)
                        .accessibilityLabel("Enter passphrase")

                    SecureField("Confirm Passphrase", text: $confirmation)
                        .textContentType(.newPassword)
                        .accessibilityLabel("Confirm passphrase")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Choose a strong passphrase you'll remember.")
                        Text("Minimum 8 characters.")
                        if showError {
                            Text("Passphrases do not match.")
                                .foregroundStyle(.red)
                        }
                    }
                    .font(.caption)
                }
            }
            .navigationTitle("Encryption Passphrase")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set") {
                        guard passphrase == confirmation, passphrase.count >= 8 else {
                            showError = true
                            return
                        }
                        onSubmit(passphrase)
                    }
                    .disabled(passphrase.count < 8)
                }
            }
        }
    }
}
