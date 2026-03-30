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

// MARK: - ConversationSummarizer

/// Summarizes older conversation messages via LLM to compress context.
///
/// Sends a batch of messages to an LLM provider with a structured summarization
/// prompt and returns the resulting text. Callers are responsible for persisting
/// the result via ``SummaryCacheManager``.
struct ConversationSummarizer: Sendable {

    /// Summarizes a batch of messages into a concise narrative.
    ///
    /// Uses a low temperature (0.3) to favour factual, deterministic output.
    /// The summarization conversation is isolated — it does not appear in the
    /// main conversation history.
    ///
    /// - Parameters:
    ///   - messages: The messages to collapse. Must be non-empty.
    ///   - maxOutputTokens: Token ceiling for the summary. Defaults to 500.
    ///   - provider: The LLM provider to call.
    ///   - config: Base configuration; temperature and maxTokens are overridden.
    /// - Returns: The summary text produced by the model.
    func summarize(
        messages: [Message],
        maxOutputTokens: Int = 500,
        provider: any LLMProvider,
        config: LLMRequestConfig
    ) async throws -> String {
        guard !messages.isEmpty else { return "" }

        let conversationText = messages.compactMap { msg -> String? in
            guard let content = msg.content else { return nil }
            return "\(msg.role.rawValue): \(content)"
        }.joined(separator: "\n")

        let prompt = """
        Summarize this conversation excerpt concisely. Focus on:
        1. Key decisions made
        2. Important facts discussed
        3. Actions taken or planned
        4. Any tool results and their outcomes

        Keep the summary under \(maxOutputTokens) tokens. Be factual and concise.

        Conversation:
        \(conversationText)
        """

        // Build an isolated summarization conversation.
        let ephemeralConversationId = "summarizer-\(UUID().uuidString)"
        let systemMessage = Message(
            conversationId: ephemeralConversationId,
            role: .system,
            content: "You are a conversation summarizer. Produce concise, factual summaries."
        )
        let userMessage = Message(
            conversationId: ephemeralConversationId,
            role: .user,
            content: prompt
        )

        let summaryConfig = LLMRequestConfig(
            maxTokens: maxOutputTokens,
            temperature: 0.3,
            systemPrompt: config.systemPrompt
        )

        var result = ""
        let stream = provider.sendMessage(
            messages: [systemMessage, userMessage],
            tools: [],
            config: summaryConfig
        )

        for try await chunk in stream {
            switch chunk {
            case .text(let t):
                result += t
            case .finished:
                break
            case .toolCall, .error:
                break
            }
        }

        Log.memory.info(
            "ConversationSummarizer: \(result.count, privacy: .public) char summary from \(messages.count, privacy: .public) messages"
        )
        return result
    }
}

// MARK: - SummaryCacheManager

/// Manages summary lifecycle: cache lookups, staleness checks, and persistence.
struct SummaryCacheManager: Sendable {

    let summaryStore: SummaryStore

    init(summaryStore: SummaryStore) {
        self.summaryStore = summaryStore
    }

    // MARK: - Cache Lookup

    /// Returns the most recent cached summary for the conversation, or `nil` if
    /// none has been created yet.
    ///
    /// A summary is considered stale only when its `endMessageId` no longer
    /// appears in `currentMessages` (i.e. messages were deleted). When new
    /// messages have been added beyond the summary's end, the summary is still
    /// returned — it covers a prefix of the history and remains valid.
    ///
    /// - Parameters:
    ///   - conversationId: The conversation to look up.
    ///   - currentMessages: The current full message list, oldest first.
    /// - Returns: The cached ``ConversationSummary``, or `nil` if none exists.
    func getCachedSummary(
        conversationId: String,
        currentMessages: [Message]
    ) async throws -> ConversationSummary? {
        guard let summary = try await summaryStore.fetchLatest(conversationId: conversationId) else {
            return nil
        }

        // If endMessageId is not in the current list the summary covers deleted
        // messages — return nil so a fresh summary is created.
        guard currentMessages.contains(where: { $0.id == summary.endMessageId }) else {
            Log.memory.debug(
                "SummaryCacheManager: summary \(summary.id, privacy: .public) endMessageId not found — treating as stale"
            )
            return nil
        }

        return summary
    }

    // MARK: - Cache Creation

    /// Summarizes a message batch, persists the result, and returns the new record.
    ///
    /// - Parameters:
    ///   - conversationId: The owning conversation.
    ///   - messages: The messages that were summarized. Must be non-empty.
    ///   - summaryText: The text produced by ``ConversationSummarizer``.
    /// - Returns: The newly persisted ``ConversationSummary``.
    /// - Throws: ``SummaryError.emptyMessages`` if `messages` is empty.
    func createSummary(
        conversationId: String,
        messages: [Message],
        summaryText: String
    ) async throws -> ConversationSummary {
        guard let first = messages.first, let last = messages.last else {
            throw SummaryError.emptyMessages
        }

        let originalTokens = messages.reduce(0) { $0 + ContextManager.estimateTokens(for: $1) }
        let summaryTokens   = ContextManager.estimateTokens(summaryText)

        let summary = ConversationSummary(
            conversationId: conversationId,
            content: summaryText,
            startMessageId: first.id,
            endMessageId: last.id,
            messageCount: messages.count,
            originalTokens: originalTokens,
            summaryTokens: summaryTokens
        )

        try await summaryStore.create(summary)

        Log.memory.info(
            "SummaryCacheManager: stored \(summary.id, privacy: .public) compression \(originalTokens, privacy: .public)→\(summaryTokens, privacy: .public) tokens"
        )

        return summary
    }
}

// MARK: - SummaryError

/// Errors thrown by the summarization pipeline.
enum SummaryError: Error, Sendable {
    /// A summarization or cache operation was called with an empty message list.
    case emptyMessages
}
