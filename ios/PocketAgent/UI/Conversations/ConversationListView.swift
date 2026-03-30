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

/// Displays the list of all conversations sorted by most recently updated.
///
/// Selecting a conversation navigates to ``ChatView`` for that conversation.
/// Swiping left on a row reveals a delete action.
/// A toolbar button creates a new conversation and navigates to it immediately.
struct ConversationListView: View {

    @Environment(AppState.self) private var appState

    @State private var conversations: [Conversation] = []
    @State private var isLoading: Bool = false
    @State private var navigationPath: [String] = []

    var body: some View {
        NavigationStack(path: $navigationPath) {
            conversationList
                .navigationTitle("Chats")
                .navigationBarTitleDisplayMode(.large)
                .toolbar { toolbarContent }
                .navigationDestination(for: String.self) { conversationId in
                    ChatView(conversationId: conversationId)
                        .environment(appState)
                }
        }
        .task { await loadConversations() }
        .onChange(of: appState.selectedConversationId) { _, newId in
            // When AppState clears the selection (e.g., New button in ChatView), pop to root.
            if newId == nil {
                navigationPath = []
            }
        }
    }

    // MARK: - List

    @ViewBuilder
    private var conversationList: some View {
        if isLoading && conversations.isEmpty {
            ProgressView("Loading…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if conversations.isEmpty {
            emptyState
        } else {
            List {
                ForEach(conversations, id: \.id) { conversation in
                    Button {
                        appState.selectedConversationId = conversation.id
                        navigationPath = [conversation.id]
                    } label: {
                        ConversationRow(conversation: conversation)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete(perform: deleteConversations)
            }
            .listStyle(.plain)
            .refreshable { await loadConversations() }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No Conversations", systemImage: "message.fill")
        } description: {
            Text("Tap + to start your first conversation.")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: createNewConversation) {
                Image(systemName: "plus")
                    .accessibilityLabel("New conversation")
            }
        }
    }

    // MARK: - Actions

    private func loadConversations() async {
        isLoading = true
        defer { isLoading = false }
        do {
            conversations = try await appState.conversationStore.fetchAll()
        } catch {
            Log.ui.error("ConversationListView.loadConversations: \(error)")
            appState.errorMessage = "Failed to load conversations: \(error.localizedDescription)"
        }
    }

    private func createNewConversation() {
        let conversation = Conversation()
        Task {
            do {
                try await appState.conversationStore.create(conversation)
                appState.selectedConversationId = conversation.id
                navigationPath = [conversation.id]
                conversations = try await appState.conversationStore.fetchAll()
            } catch {
                Log.ui.error("ConversationListView.createNewConversation: \(error)")
                appState.errorMessage = "Could not create conversation: \(error.localizedDescription)"
            }
        }
    }

    private func deleteConversations(at offsets: IndexSet) {
        let idsToDelete = offsets.map { conversations[$0].id }
        Task {
            do {
                for id in idsToDelete {
                    try await appState.conversationStore.delete(id)
                }
                conversations = try await appState.conversationStore.fetchAll()
                // Clear selection if the active conversation was deleted
                if let selected = appState.selectedConversationId, idsToDelete.contains(selected) {
                    appState.selectedConversationId = nil
                    navigationPath = []
                }
            } catch {
                Log.ui.error("ConversationListView.deleteConversations: \(error)")
                appState.errorMessage = "Could not delete conversation: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - ConversationRow

/// A single row in the conversation list showing title, preview, and timestamp.
private struct ConversationRow: View {

    let conversation: Conversation

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "message.fill")
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 44, height: 44)
                .background(Color.accentColor.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(conversation.title ?? "New Conversation")
                        .font(.headline)
                        .lineLimit(1)

                    Spacer()

                    Text(conversation.updatedDate, style: .relative)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text(conversation.updatedDate, style: .date)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 6)
        .accessibilityLabel("\(conversation.title ?? "New Conversation"), updated \(conversation.updatedDate.formatted(.relative(presentation: .named)))")
    }
}

// MARK: - Preview

#Preview {
    if let db = try? AppDatabase.inMemory() {
        ConversationListView()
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
