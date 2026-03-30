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

/// Main conversation interface showing a scrollable message history and an input bar.
///
/// Pass a `conversationId` to display and continue an existing conversation.
/// Messages are loaded from `MessageStore` on appear and refreshed after each send.
///
/// The view shows a prompt to configure a provider when none is set up,
/// and shows a streaming placeholder bubble while `AppState.isStreaming` is true.
struct ChatView: View {

    /// The identifier of the conversation to display.
    let conversationId: String

    @Environment(AppState.self) private var appState

    @State private var messages: [Message] = []
    @State private var inputText: String = ""
    @State private var isLoadingMessages: Bool = false
    @State private var hasMoreMessages: Bool = true
    @State private var isLoadingOlder: Bool = false

    /// Number of messages to load per page.
    private static let pageSize = 50

    var body: some View {
        VStack(spacing: 0) {
            // Offline banner — shown with animation when connectivity is lost.
            OfflineIndicatorView(isOffline: appState.isOffline)
                .animation(.easeInOut(duration: 0.3), value: appState.isOffline)
                .padding(.top, 4)

            if appState.activeProvider == nil {
                noProviderPrompt
            } else {
                messageList
            }

            Divider()

            MessageInput(
                text: $inputText,
                isStreaming: appState.isStreaming,
                voiceManager: appState.voiceSessionManager,
                onSend: performSend
            )
        }
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .task { await loadMessages() }
        .fullScreenCover(isPresented: Binding(
            get: { appState.cameraUIBridge.presentCamera },
            set: { _ in }
        )) {
            CameraView(
                bridge: appState.cameraUIBridge,
                camera: "back"
            )
        }
        .sheet(isPresented: Binding(
            get: { appState.cameraUIBridge.presentPicker },
            set: { _ in }
        )) {
            PhotoPickerView { image in
                appState.cameraUIBridge.deliver(image)
            }
        }
    }

    // MARK: - Subviews

    private var noProviderPrompt: some View {
        ContentUnavailableView {
            Label("No AI Provider", systemImage: "brain")
        } description: {
            Text("Set up a provider in Settings to start chatting.")
        } actions: {
            // Space for a future deep-link button
        }
        .frame(maxHeight: .infinity)
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    // Load-more trigger at the top of the list.
                    if hasMoreMessages {
                        Color.clear
                            .frame(height: 1)
                            .id("load_more_trigger")
                            .onAppear { Task { await loadOlderMessages() } }
                    }

                    if isLoadingOlder {
                        ProgressView()
                            .padding(.vertical, 12)
                            .id("loading_older_indicator")
                    }

                    ForEach(messages, id: \.id) { message in
                        MessageBubble(message: message, reportStore: appState.contentReportStore)
                            .id(message.id)
                            .padding(.horizontal, 4)
                    }

                    if appState.isStreaming {
                        streamingPlaceholder
                            .id("streaming_placeholder")
                            .padding(.horizontal, 4)
                    }

                    if isLoadingMessages {
                        ProgressView()
                            .padding(.vertical, 20)
                            .id("loading_indicator")
                    }

                    // Invisible anchor for scrolling to bottom
                    Color.clear
                        .frame(height: 1)
                        .id("scroll_bottom")
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)
                .padding(.bottom, 4)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) {
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: appState.isStreaming) {
                scrollToBottom(proxy: proxy)
            }
        }
    }

    private var streamingPlaceholder: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Thinking…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                StreamingText(text: "", isStreaming: true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(.systemGray5))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            Spacer(minLength: 60)
        }
        .accessibilityLabel("Assistant is thinking")
        .accessibilityAddTraits(.updatesFrequently)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            HStack(spacing: 8) {
                CostIndicatorView(cost: appState.currentConversationCost)
                Button {
                    appState.selectedConversationId = nil
                } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel("New conversation")
                }
            }
        }
    }

    // MARK: - Helpers

    private var navigationTitle: String {
        // Use first few words of the first user message as a title fallback
        messages.first(where: { $0.role == Message.Role.user })
            .flatMap { $0.content }
            .map { String($0.prefix(30)) } ?? "Chat"
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.15)) {
            proxy.scrollTo("scroll_bottom", anchor: .bottom)
        }
    }

    // MARK: - Data Loading

    private func loadMessages() async {
        isLoadingMessages = true
        defer { isLoadingMessages = false }
        do {
            let recent = try await appState.messageStore.fetchRecentMessages(
                conversationId,
                limit: Self.pageSize
            )
            messages = recent
            hasMoreMessages = recent.count >= Self.pageSize
            if let guard_ = appState.spendingGuard {
                appState.currentConversationCost = await guard_.conversationSpend(conversationId: conversationId)
            }
        } catch {
            Log.ui.error("ChatView.loadMessages: \(error)")
            appState.errorMessage = "Failed to load messages: \(error.localizedDescription)"
        }
    }

    /// Loads older messages when the user scrolls to the top of the conversation.
    private func loadOlderMessages() async {
        guard hasMoreMessages, !isLoadingOlder else { return }
        isLoadingOlder = true
        defer { isLoadingOlder = false }
        do {
            let earliestTimestamp = messages.first?.createdAt
            let older = try await appState.messageStore.fetchRecentMessages(
                conversationId,
                limit: Self.pageSize,
                beforeTimestamp: earliestTimestamp
            )
            if older.isEmpty {
                hasMoreMessages = false
            } else {
                hasMoreMessages = older.count >= Self.pageSize
                messages = older + messages
            }
        } catch {
            Log.ui.error("ChatView.loadOlderMessages: \(error)")
        }
    }

    /// Reloads the most recent page of messages, preserving any older messages the user
    /// has already scrolled into.
    private func reloadTail() async {
        do {
            let totalCount = try await appState.messageStore.messageCount(
                forConversation: conversationId
            )
            let alreadyLoadedOlder = max(0, messages.count - Self.pageSize)
            let tailMessages = try await appState.messageStore.fetchRecentMessages(
                conversationId,
                limit: Self.pageSize
            )
            if alreadyLoadedOlder > 0 {
                // Keep older messages already loaded, replace only the tail.
                let olderSlice = Array(messages.prefix(alreadyLoadedOlder))
                messages = olderSlice + tailMessages
            } else {
                messages = tailMessages
            }
            hasMoreMessages = totalCount > messages.count
        } catch {
            Log.ui.error("ChatView.reloadTail: \(error)")
        }
    }

    // MARK: - Send Action

    private func performSend() {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        guard let agentLoop = appState.agentLoop else {
            appState.errorMessage = "No AI provider configured. Add one in Settings."
            return
        }

        // When offline, queue the message and inform the user.
        if appState.isOffline, let queue = appState.offlineQueue {
            Task {
                await queue.enqueue(QueuedMessage(conversationId: conversationId, text: trimmed))
            }
            inputText = ""
            appState.errorMessage = "You're offline. Your message will be sent when connectivity is restored."
            return
        }

        inputText = ""

        // Optimistically show the user message before the DB round-trip.
        let optimisticMessage = Message(
            conversationId: conversationId,
            role: Message.Role.user,
            content: trimmed
        )
        messages.append(optimisticMessage)

        let config = LLMRequestConfig(
            model: appState.activeProvider?.defaultModel,
            systemPrompt: appState.currentSystemPrompt
        )

        appState.isStreaming = true

        Task { @MainActor in
            defer { appState.isStreaming = false }
            do {
                // AgentLoop persists the user message, streams the LLM response,
                // handles any tool calls, and persists the assistant message.
                let stream = await agentLoop.sendMessage(
                    trimmed,
                    conversationId: conversationId,
                    config: config
                )
                for try await chunk in stream {
                    if case .error(let e) = chunk { throw e }
                }
                // Reload tail to show the fully-persisted assistant response.
                await reloadTail()
                if let guard_ = appState.spendingGuard {
                    appState.currentConversationCost = await guard_.conversationSpend(conversationId: conversationId)
                }
            } catch {
                Log.ui.error("ChatView.performSend: \(error)")
                // If the error indicates we went offline mid-send, queue for retry.
                if ErrorRecovery.shouldQueue(error: error), let queue = appState.offlineQueue {
                    Task {
                        await queue.enqueue(QueuedMessage(conversationId: conversationId, text: trimmed))
                    }
                    appState.errorMessage = "Connection lost. Message queued for retry."
                } else {
                    appState.errorMessage = "Chat error: \(error.localizedDescription)"
                }
                // Sync UI with DB state after error.
                if let reloaded = try? await appState.messageStore.fetchRecentMessages(
                    conversationId,
                    limit: Self.pageSize
                ) {
                    messages = reloaded
                }
            }
        }
    }
}

// MARK: - Preview

#Preview {
    if let db = try? AppDatabase.inMemory() {
        let state = AppState(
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
        )
        NavigationStack {
            ChatView(conversationId: "preview-conversation")
                .environment(state)
        }
    }
}
