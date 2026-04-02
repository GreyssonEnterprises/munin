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

import Foundation
import os

// MARK: - AgentLoop

/// Orchestrates the LLM ↔ tool-execution loop for a single conversation.
///
/// Responsibilities:
/// 1. Accept user input and persist it.
/// 2. Build context (system prompt + trimmed message history + memory context).
/// 3. Stream from the LLM provider, forwarding chunks to the caller.
/// 4. Detect tool calls, execute them via ``ToolRegistry``, and loop.
/// 5. Persist all messages (user, assistant, tool results) via ``MessageStore``.
/// 6. Run post-conversation hooks (fact extraction, knowledge graph extraction).
actor AgentLoop {

    /// A hook that runs after a conversation turn completes successfully.
    ///
    /// Receives the full message history, conversation ID, provider, and config
    /// so it can perform background tasks like fact extraction or graph building.
    typealias PostConversationHook = @Sendable (
        _ messages: [Message],
        _ conversationId: String,
        _ provider: any LLMProvider,
        _ config: LLMRequestConfig
    ) async -> Void

    // MARK: - Dependencies

    let provider: any LLMProvider
    let conversationStore: ConversationStore
    let messageStore: MessageStore
    let toolRegistry: ToolRegistry

    /// Optional memory retriever for injecting long-term memory into context.
    let memoryRetriever: (any MemoryRetriever)?

    /// Formats retrieved memories into system prompt sections.
    let memoryFormatter: MemoryFormatter?

    /// Token budget allocation for context assembly.
    let contextBudget: ContextBudget

    /// Hooks that run after each conversation turn (e.g. fact extraction, graph extraction).
    let postConversationHooks: [PostConversationHook]

    /// Maximum tool-call/response rounds before aborting to prevent infinite loops.
    private let maxToolRounds = 10

    /// Optional spending guard that enforces per-period cost limits.
    let spendingGuard: SpendingGuard?

    /// Optional content filter applied to every complete assistant response
    /// before it is persisted. When `nil`, no filtering is performed.
    let contentFilter: ContentFilterService?

    private var currentTask: Task<Void, Never>?

    // MARK: - Init

    /// Creates an `AgentLoop` with its required dependencies.
    ///
    /// Prefer ``AgentCoordinator/buildAgentLoop(for:using:)`` in production code;
    /// inject dependencies directly only in tests.
    init(
        provider: any LLMProvider,
        conversationStore: ConversationStore,
        messageStore: MessageStore,
        toolRegistry: ToolRegistry = ToolRegistry(),
        memoryRetriever: (any MemoryRetriever)? = nil,
        memoryFormatter: MemoryFormatter? = nil,
        contextBudget: ContextBudget = .default,
        postConversationHooks: [PostConversationHook] = [],
        spendingGuard: SpendingGuard? = nil,
        contentFilter: ContentFilterService? = nil
    ) {
        self.provider = provider
        self.conversationStore = conversationStore
        self.messageStore = messageStore
        self.toolRegistry = toolRegistry
        self.memoryRetriever = memoryRetriever
        self.memoryFormatter = memoryFormatter
        self.contextBudget = contextBudget
        self.postConversationHooks = postConversationHooks
        self.spendingGuard = spendingGuard
        self.contentFilter = contentFilter
    }

    // MARK: - Public API

    /// Sends a user message and returns a streaming sequence of response chunks.
    ///
    /// Yields `.text`, `.toolCall`, and `.finished` chunks. Cancels any in-flight
    /// stream before starting a new one.
    ///
    /// - Parameters:
    ///   - text: The user's message text.
    ///   - conversationId: Identifier of the conversation to append messages to.
    ///   - config: LLM request settings (model, temperature, system prompt, etc.).
    /// - Returns: An ``AsyncThrowingStream`` of ``StreamChunk`` values.
    func sendMessage(
        _ text: String,
        conversationId: String,
        config: LLMRequestConfig
    ) -> AsyncThrowingStream<StreamChunk, Error> {
        // Cancel any in-flight operation.
        currentTask?.cancel()
        currentTask = nil

        // Capture Sendable dependencies before leaving actor isolation.
        let provider = self.provider
        let conversationStore = self.conversationStore
        let messageStore = self.messageStore
        let toolRegistry = self.toolRegistry
        let maxRounds = self.maxToolRounds
        let memRetriever = self.memoryRetriever
        let memFormatter = self.memoryFormatter
        let ctxBudget = self.contextBudget
        let hooks = self.postConversationHooks
        let spendGuard = self.spendingGuard
        let contentFlt = self.contentFilter

        let (stream, continuation) = AsyncThrowingStream.makeStream(of: StreamChunk.self, throwing: Error.self)

        let task = Task {
            do {
                try await AgentLoop.runLoop(
                    userText: text,
                    conversationId: conversationId,
                    config: config,
                    provider: provider,
                    conversationStore: conversationStore,
                    messageStore: messageStore,
                    toolRegistry: toolRegistry,
                    maxToolRounds: maxRounds,
                    memoryRetriever: memRetriever,
                    memoryFormatter: memFormatter,
                    contextBudget: ctxBudget,
                    postConversationHooks: hooks,
                    spendingGuard: spendGuard,
                    contentFilter: contentFlt,
                    continuation: continuation
                )
            } catch is CancellationError {
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }

        currentTask = task
        continuation.onTermination = { [task] _ in task.cancel() }

        return stream
    }

    /// Cancels any active streaming operation.
    func cancel() {
        currentTask?.cancel()
        currentTask = nil
    }

    // MARK: - Core Loop

    /// Executes the full LLM ↔ tool interaction loop.
    ///
    /// This is a `static` function so it can run inside a `Task` without capturing
    /// the actor, which would violate Swift 6 Sendable requirements.
    private static func runLoop(
        userText: String,
        conversationId: String,
        config: LLMRequestConfig,
        provider: any LLMProvider,
        conversationStore: ConversationStore,
        messageStore: MessageStore,
        toolRegistry: ToolRegistry,
        maxToolRounds: Int,
        memoryRetriever: (any MemoryRetriever)?,
        memoryFormatter: MemoryFormatter?,
        contextBudget: ContextBudget,
        postConversationHooks: [PostConversationHook],
        spendingGuard: SpendingGuard?,
        contentFilter: ContentFilterService?,
        continuation: AsyncThrowingStream<StreamChunk, Error>.Continuation
    ) async throws {
        let startTime = Date()
        Log.agent.info("Turn start: conversation=\(conversationId, privacy: .public)")

        // 1. Persist the user message.
        let userMessage = Message(
            conversationId: conversationId,
            role: Message.Role.user,
            content: userText
        )
        try await messageStore.create(userMessage)

        // 2. Get available tools.
        let toolDefinitions = await toolRegistry.definitions()

        // 2b. Retrieve and format memory context (once per turn, not per round).
        let memoryContext = await AgentLoopHelpers.retrieveMemoryContext(
            query: userText,
            retriever: memoryRetriever,
            formatter: memoryFormatter,
            budget: contextBudget
        )

        // Build the full system prompt with memory context prepended.
        let fullSystemPrompt = AgentLoopHelpers.buildFullSystemPrompt(
            base: config.systemPrompt,
            memoryContext: memoryContext
        )

        // 3. Spend-guard check before making any LLM call.
        let blocked = try await AgentLoopHelpers.checkSpendingGuard(
            spendingGuard,
            conversationId: conversationId,
            messageStore: messageStore,
            continuation: continuation
        )
        if blocked { return }

        // Track accumulated output tokens for usage recording.
        var totalInputText = ""
        var totalOutputText = ""

        // Cache message history across rounds to avoid redundant DB fetches.
        var cachedHistory = try await messageStore.fetchByConversation(conversationId)

        // 4. Loop: LLM call → optional tool execution → repeat.
        for round in 0..<maxToolRounds {
            try Task.checkCancellation()
            Log.agent.debug("Round \(round, privacy: .public): calling provider")

            // Use cached history (refreshed only when new messages are persisted).
            let history = cachedHistory

            // Build trimmed context.
            let contextMessages = ContextManager.buildContext(
                systemPrompt: fullSystemPrompt,
                conversationHistory: history,
                tools: toolDefinitions,
                maxContextTokens: contextBudget.maxContextTokens,
                responseReserve: contextBudget.responseReserve
            )

            // Stream from provider.
            var textBuffer = ""
            var collectedToolCalls: [(id: String, name: String, arguments: String)] = []

            // Accumulate input text for usage estimation (once per turn, first round only).
            if round == 0 {
                totalInputText = contextMessages.compactMap { $0.content }.joined(separator: " ")
            }

            let llmStream = provider.sendMessage(
                messages: contextMessages,
                tools: toolDefinitions,
                config: config
            )

            for try await chunk in llmStream {
                try Task.checkCancellation()
                switch chunk {
                case .text(let t):
                    textBuffer += t
                    totalOutputText += t
                    continuation.yield(.text(t))
                case .toolCall(let id, let name, let arguments):
                    collectedToolCalls.append((id: id, name: name, arguments: arguments))
                    continuation.yield(.toolCall(id: id, name: name, arguments: arguments))
                case .finished:
                    break  // Stream terminates after this; handled below.
                case .error(let e):
                    throw e
                }
            }

            // 4a. Apply content filtering to the complete assistant response.
            var filteredText = textBuffer
            if let filter = contentFilter, !textBuffer.isEmpty {
                let filterResult = await filter.filter(textBuffer)
                switch filterResult {
                case .pass:
                    break
                case .flagged(let reason):
                    filteredText = textBuffer + "\n\n*[Content Notice: Response may contain sensitive content — \(reason).]*"
                case .blocked(let reason):
                    filteredText = "[Response removed by content safety filter: \(reason)]"
                    continuation.yield(.text(filteredText))
                    Log.agent.warning("AgentLoop: assistant response blocked — \(reason, privacy: .public)")
                }
            }

            // 4b. Persist the assistant's response.
            let toolCallsJSON: String? = {
                guard !collectedToolCalls.isEmpty else { return nil }
                let arr = collectedToolCalls.map { ["id": $0.id, "name": $0.name, "arguments": $0.arguments] }
                guard let data = try? JSONSerialization.data(withJSONObject: arr) else { return nil }
                return String(data: data, encoding: .utf8)
            }()

            let assistantMessage = Message(
                conversationId: conversationId,
                role: Message.Role.assistant,
                content: filteredText.isEmpty ? nil : filteredText,
                toolCalls: toolCallsJSON
            )
            try await messageStore.create(assistantMessage)
            cachedHistory.append(assistantMessage)

            // 5. If no tool calls were requested, the loop is complete.
            if collectedToolCalls.isEmpty {
                break
            }

            Log.agent.info("Round \(round, privacy: .public): \(collectedToolCalls.count, privacy: .public) tool call(s)")

            // 6. Execute tools and persist results.
            for toolCall in collectedToolCalls {
                Log.agent.info("Tool dispatch: \(toolCall.name, privacy: .public)")
                let result: String
                do {
                    result = try await toolRegistry.execute(
                        name: toolCall.name,
                        arguments: toolCall.arguments
                    )
                } catch {
                    Log.agent.error("Tool error '\(toolCall.name, privacy: .public)': \(error)")
                    result = "Error executing tool '\(toolCall.name)': \(error.localizedDescription)"
                }

                let toolResultMessage = Message(
                    conversationId: conversationId,
                    role: Message.Role.tool,
                    content: result,
                    toolCallId: toolCall.id
                )
                try await messageStore.create(toolResultMessage)
                cachedHistory.append(toolResultMessage)
            }

            // If we've hit the safety ceiling without finishing, break and report.
            if round == maxToolRounds - 1 {
                Log.agent.warning("Tool round limit \(maxToolRounds, privacy: .public) reached — stopping")
                let limitMessage = Message(
                    conversationId: conversationId,
                    role: Message.Role.assistant,
                    content: "[Tool call limit reached — stopping after \(maxToolRounds) rounds.]"
                )
                try await messageStore.create(limitMessage)
                cachedHistory.append(limitMessage)
                continuation.yield(.text(limitMessage.content ?? ""))
                break
            }
        }

        // 7. Update the conversation's timestamp.
        if var conversation = try? await conversationStore.fetchById(conversationId) {
            conversation.updatedAt = Int64(Date().timeIntervalSince1970)
            try? await conversationStore.update(conversation)
        }

        // 7b. Record API usage (approximate token counts from text length: ~4 chars/token).
        await AgentLoopHelpers.recordUsage(
            guard_: spendingGuard,
            conversationId: conversationId,
            modelId: config.model,
            inputText: totalInputText,
            outputText: totalOutputText
        )

        // 7c. Fire post-conversation hooks (fact extraction, knowledge graph, etc.).
        await AgentLoopHelpers.runPostConversationHooks(
            postConversationHooks,
            messages: cachedHistory,
            conversationId: conversationId,
            provider: provider,
            config: config
        )

        // 8. Signal completion.
        let duration = Date().timeIntervalSince(startTime)
        Log.agent.info("Turn complete: conversation=\(conversationId, privacy: .public), duration=\(String(format: "%.3f", duration), privacy: .public)s")
        continuation.yield(.finished)
        continuation.finish()
    }
}
