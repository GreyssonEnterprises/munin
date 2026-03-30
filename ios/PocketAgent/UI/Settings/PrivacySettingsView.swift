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

// MARK: - PrivacySettingsView

/// GDPR-oriented data management screen reachable via Settings → Privacy → Data & Privacy.
///
/// Provides:
/// - Full data export (JSON) via share sheet.
/// - Selective deletion of conversations or memories.
/// - Nuclear "Delete All Data" option that wipes every user-generated record.
struct PrivacySettingsView: View {

    @Environment(AppState.self) private var appState

    // Alert state
    @State private var showDeleteAllAlert = false
    @State private var deleteAllCount: DeleteAllCount = .zero

    // Success / error banner
    @State private var bannerMessage: String? = nil
    @State private var bannerIsError: Bool = false

    // Export
    @State private var exportURL: URL? = nil
    @State private var showShareSheet = false
    @State private var isExporting = false

    // Counts for button subtitles
    @State private var conversationCount: Int = 0
    @State private var memoryCount: Int = 0

    var body: some View {
        List {
            exportSection
            deleteConversationsSection
            deleteMemoriesSection
            deleteAllSection
        }
        .navigationTitle("Data & Privacy")
        .navigationBarTitleDisplayMode(.large)
        .task { await loadCounts() }
        .alert("Delete All Data", isPresented: $showDeleteAllAlert) {
            Button("Delete Everything", role: .destructive) {
                Task { await performDeleteAll() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(deleteAllAlertBody)
        }
        .sheet(isPresented: $showShareSheet, onDismiss: cleanupExportFile) {
            if let url = exportURL {
                ShareSheet(items: [url])
            }
        }
        .overlay(alignment: .bottom) {
            if let msg = bannerMessage {
                BannerView(message: msg, isError: bannerIsError) {
                    bannerMessage = nil
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .padding(.bottom, 16)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: bannerMessage)
    }

    // MARK: - Sections

    private var exportSection: some View {
        Section {
            Button {
                Task { await exportData() }
            } label: {
                if isExporting {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("Preparing export…")
                    }
                } else {
                    Label("Export My Data", systemImage: "square.and.arrow.up")
                }
            }
            .disabled(isExporting)
        } header: {
            Text("Data Export")
        } footer: {
            Text("Creates a JSON file with your conversations, memories, and knowledge graph. API keys are never included.")
                .font(.caption)
        }
    }

    private var deleteConversationsSection: some View {
        Section {
            NavigationLink {
                DeleteConversationsView(onDeleted: { count in
                    conversationCount = max(0, conversationCount - count)
                    appState.selectedConversationId = nil
                    showBanner("\(count) \(count == 1 ? "conversation" : "conversations") deleted")
                })
                .environment(appState)
            } label: {
                HStack {
                    Label("Delete Conversations", systemImage: "bubble.left.and.bubble.right")
                    Spacer()
                    if conversationCount > 0 {
                        Text("\(conversationCount)")
                            .foregroundStyle(.secondary)
                            .font(.subheadline)
                    }
                }
            }
        } header: {
            Text("Selective Deletion")
        } footer: {
            Text("Choose individual conversations to remove. Messages are deleted with their conversation.")
                .font(.caption)
        }
    }

    private var deleteMemoriesSection: some View {
        Section {
            NavigationLink {
                DeleteMemoriesView(onDeleted: { count in
                    memoryCount = max(0, memoryCount - count)
                    showBanner("\(count) \(count == 1 ? "memory" : "memories") deleted")
                })
                .environment(appState)
            } label: {
                HStack {
                    Label("Delete Memories", systemImage: "brain")
                    Spacer()
                    if memoryCount > 0 {
                        Text("\(memoryCount)")
                            .foregroundStyle(.secondary)
                            .font(.subheadline)
                    }
                }
            }
        } footer: {
            Text("Choose individual memories to remove. Vault memories are protected and shown separately.")
                .font(.caption)
        }
    }

    private var deleteAllSection: some View {
        Section {
            Button(role: .destructive) {
                Task { await prepareDeleteAll() }
            } label: {
                Label("Delete All Data", systemImage: "trash")
            }
            .accessibilityLabel("Delete all data permanently")
        } header: {
            Text("Danger Zone")
        } footer: {
            Text("Permanently wipes all conversations, memories, knowledge graph, activity log, and usage records. This action cannot be undone.")
                .font(.caption)
        }
    }

    // MARK: - Actions

    private func loadCounts() async {
        do {
            async let convs = appState.conversationStore.fetchAll()
            async let mems  = appState.memoryStore.count()
            conversationCount = try await convs.count
            memoryCount       = try await mems
        } catch {
            Log.ui.error("PrivacySettingsView.loadCounts: \(error)")
        }
    }

    private func exportData() async {
        isExporting = true
        defer { isExporting = false }
        do {
            let exporter = DataExporter(
                conversationStore: appState.conversationStore,
                messageStore: appState.messageStore,
                memoryStore: appState.memoryStore,
                knowledgeGraphStore: appState.knowledgeGraphStore
            )
            let url = try await exporter.exportToTemporaryFile()
            exportURL = url
            showShareSheet = true
        } catch {
            Log.ui.error("PrivacySettingsView.exportData: \(error)")
            showBanner("Export failed: \(error.localizedDescription)", isError: true)
        }
    }

    private func cleanupExportFile() {
        guard let url = exportURL else { return }
        try? FileManager.default.removeItem(at: url)
        exportURL = nil
    }

    private func prepareDeleteAll() async {
        do {
            async let convs = appState.conversationStore.fetchAll()
            async let mems  = appState.memoryStore.count()
            async let ents  = appState.knowledgeGraphStore.entityCount()
            deleteAllCount = try await DeleteAllCount(
                conversations: convs.count,
                memories: mems,
                entities: ents
            )
            showDeleteAllAlert = true
        } catch {
            Log.ui.error("PrivacySettingsView.prepareDeleteAll: \(error)")
            showDeleteAllAlert = true
        }
    }

    private func performDeleteAll() async {
        do {
            // Order matters: delete child records before parents where no CASCADE exists.
            try await appState.memoryStore.deleteAll()
            try await appState.knowledgeGraphStore.deleteAllEntities()
            try await appState.summaryStore.deleteAll()
            try await appState.auditStore.deleteAll()
            if let usageStore = appState.usageStore {
                try await usageStore.deleteAll()
            }
            // Conversations last — CASCADE removes messages.
            try await appState.conversationStore.deleteAll()

            // Reset navigation so no stale conversation is shown.
            appState.selectedConversationId = nil
            await loadCounts()
            showBanner("All data deleted")
        } catch {
            Log.ui.error("PrivacySettingsView.performDeleteAll: \(error)")
            showBanner("Deletion failed: \(error.localizedDescription)", isError: true)
        }
    }

    private var deleteAllAlertBody: String {
        var parts: [String] = []
        if deleteAllCount.conversations > 0 {
            parts.append("\(deleteAllCount.conversations) conversation\(deleteAllCount.conversations == 1 ? "" : "s")")
        }
        if deleteAllCount.memories > 0 {
            parts.append("\(deleteAllCount.memories) \(deleteAllCount.memories == 1 ? "memory" : "memories")")
        }
        if deleteAllCount.entities > 0 {
            parts.append("\(deleteAllCount.entities) knowledge \(deleteAllCount.entities == 1 ? "entity" : "entities")")
        }
        if parts.isEmpty {
            return "This will permanently delete all app data. This action cannot be undone."
        }
        let list = parts.joined(separator: ", ")
        return "This will permanently delete \(list), plus all activity log and usage records. This action cannot be undone."
    }

    private func showBanner(_ message: String, isError: Bool = false) {
        bannerIsError = isError
        bannerMessage = message
        Task {
            try? await Task.sleep(for: .seconds(3))
            if bannerMessage == message {
                bannerMessage = nil
            }
        }
    }
}

// MARK: - Preview

#Preview {
    if let db = try? AppDatabase.inMemory() {
        NavigationStack {
            PrivacySettingsView()
                .environment(AppState(
                    conversationStore:    ConversationStore(dbQueue: db.dbQueue),
                    messageStore:         MessageStore(dbQueue: db.dbQueue),
                    providerStore:        ProviderStore(dbQueue: db.dbQueue),
                    providerHealthStore:  ProviderHealthStore(dbQueue: db.dbQueue),
                    scheduledTaskStore:   ScheduledTaskStore(dbQueue: db.dbQueue),
                    permissionStore:      PermissionStore(dbQueue: db.dbQueue),
                    auditStore:           AuditStore(dbQueue: db.dbQueue),
                    memoryStore:          MemoryStore(dbQueue: db.dbQueue),
                    knowledgeGraphStore:  KnowledgeGraphStore(dbQueue: db.dbQueue),
                    summaryStore:         SummaryStore(dbQueue: db.dbQueue)
                ))
        }
    }
}
