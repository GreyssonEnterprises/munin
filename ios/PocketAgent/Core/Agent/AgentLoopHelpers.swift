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

// MARK: - AgentLoop Helpers

/// Static helper methods extracted from ``AgentLoop/runLoop`` to keep the
/// main actor file under the 400-line guideline.
///
/// All methods are pure or self-contained — no actor isolation required.
enum AgentLoopHelpers {

    // MARK: - Memory Context

    /// Retrieves long-term memories and formats them into a context string.
    ///
    /// Returns an empty string when no retriever/formatter is provided or when
    /// retrieval fails (failure is logged but non-fatal).
    static func retrieveMemoryContext(
        query: String,
        retriever: (any MemoryRetriever)?,
        formatter: MemoryFormatter?,
        budget: ContextBudget
    ) async -> String {
        guard let retriever, let formatter else { return "" }
        do {
            let memories = try await retriever.retrieve(
                query: query,
                limit: 20,
                minRelevance: 0.1,
                includeVault: true,
                includeGraphContext: true
            )
            guard !memories.isEmpty else { return "" }
            let context = formatter.formatForContext(
                memories: memories,
                budget: budget.memoryBudget + budget.vaultBudget
            )
            Log.agent.debug(
                "Memory context: \(memories.count, privacy: .public) memories, \(ContextManager.estimateTokens(context), privacy: .public) tokens"
            )
            return context
        } catch {
            Log.agent.error("Memory retrieval failed (non-fatal): \(error)")
            return ""
        }
    }

    /// Combines optional memory context with the base system prompt.
    static func buildFullSystemPrompt(
        base: String?,
        memoryContext: String
    ) -> String {
        let basePrompt = base ?? ""
        if memoryContext.isEmpty {
            return basePrompt
        } else if basePrompt.isEmpty {
            return memoryContext
        } else {
            return "\(memoryContext)\n\n\(basePrompt)"
        }
    }

    // MARK: - Spending Guard

    /// Checks the spending guard and, if blocked, yields a message to the
    /// continuation, persists it, and returns `true` to signal the caller should stop.
    static func checkSpendingGuard(
        _ guard_: SpendingGuard?,
        conversationId: String,
        messageStore: MessageStore,
        continuation: AsyncThrowingStream<StreamChunk, Error>.Continuation
    ) async throws -> Bool {
        guard let guard_ else { return false }
        let decision = await guard_.canSpend()
        if case .blocked(let reason) = decision {
            Log.agent.warning("SpendingGuard blocked request: \(reason, privacy: .public)")
            let limitMsg = "[Request blocked: \(reason)]"
            continuation.yield(.text(limitMsg))
            let blockedMessage = Message(
                conversationId: conversationId,
                role: Message.Role.assistant,
                content: limitMsg
            )
            try await messageStore.create(blockedMessage)
            continuation.yield(.finished)
            continuation.finish()
            return true
        }
        return false
    }

    // MARK: - Usage Recording

    /// Records approximate API usage with the spending guard (if present).
    static func recordUsage(
        guard_: SpendingGuard?,
        conversationId: String,
        modelId: String?,
        inputText: String,
        outputText: String
    ) async {
        guard let guard_, let modelId else { return }
        let tokensIn  = max(1, inputText.count / 4)
        let tokensOut = max(1, outputText.count / 4)
        await guard_.recordUsage(
            conversationId: conversationId,
            modelId: modelId,
            tokensIn: tokensIn,
            tokensOut: tokensOut
        )
    }

    // MARK: - Post-Conversation Hooks

    /// Fires all post-conversation hooks concurrently in a task group.
    static func runPostConversationHooks(
        _ hooks: [AgentLoop.PostConversationHook],
        messages: [Message],
        conversationId: String,
        provider: any LLMProvider,
        config: LLMRequestConfig
    ) async {
        guard !hooks.isEmpty else { return }
        Log.agent.debug("Running \(hooks.count, privacy: .public) post-conversation hook(s)")
        await withTaskGroup(of: Void.self) { group in
            for hook in hooks {
                group.addTask {
                    await hook(messages, conversationId, provider, config)
                }
            }
        }
        Log.agent.debug("Post-conversation hooks complete")
    }
}
