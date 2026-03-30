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

// MARK: - ContextManager

/// Assembles and trims the message window sent to an LLM on each turn.
///
/// Uses a rough character-based token estimate (~4 chars per token for English text)
/// which is adequate for context window management without importing a tokeniser.
struct ContextManager: Sendable {

    // MARK: - Token Estimation

    /// Estimates the token count for a string.
    ///
    /// Uses the cl100k_base approximation of ~4 characters per token.
    /// The result is always at least 1 to avoid divide-by-zero downstream.
    static func estimateTokens(_ text: String) -> Int {
        max(1, (text.count + 3) / 4)
    }

    /// Estimates the token footprint of a single ``Message``.
    static func estimateTokens(for message: Message) -> Int {
        var chars = message.role.rawValue.count + 4  // role + overhead per message
        if let content = message.content { chars += content.count }
        if let toolCalls = message.toolCalls { chars += toolCalls.count }
        if let toolCallId = message.toolCallId { chars += toolCallId.count }
        return max(1, (chars + 3) / 4)
    }

    // MARK: - History Trimming

    /// Trims a message history to fit within a token budget.
    ///
    /// Strategy:
    /// 1. The most recent user message is always retained.
    /// 2. Oldest messages are dropped first until the history fits.
    /// 3. The budget consumed by the response reserve is subtracted from
    ///    `maxTokens` before fitting.
    ///
    /// - Parameters:
    ///   - messages: Full conversation history (oldest first).
    ///   - maxTokens: Maximum total token budget.
    ///   - reserveForResponse: Tokens to reserve for the model's reply.
    /// - Returns: A trimmed message array that fits within the remaining budget.
    static func trimHistory(
        messages: [Message],
        maxTokens: Int,
        reserveForResponse: Int
    ) -> [Message] {
        let budget = max(0, maxTokens - reserveForResponse)
        guard !messages.isEmpty else { return [] }

        // Always keep the last user message.
        let lastMessage = messages[messages.count - 1]
        var usedTokens = estimateTokens(for: lastMessage)

        // Walk backwards through the rest, collecting messages that fit.
        // Append in reverse order, then reverse once at the end — O(n) total
        // instead of O(n²) from repeated insert-at-zero.
        var kept: [Message] = []
        for i in stride(from: messages.count - 2, through: 0, by: -1) {
            let msg = messages[i]
            let cost = estimateTokens(for: msg)
            if usedTokens + cost <= budget {
                kept.append(msg)
                usedTokens += cost
            }
            // Keep walking even if this one didn't fit — a shorter earlier
            // message might still fit.
        }
        kept.reverse()
        kept.append(lastMessage)

        return kept
    }

    // MARK: - Context Building

    /// Builds the full message array to send to the LLM for one turn.
    ///
    /// - Parameters:
    ///   - systemPrompt: The system-level instruction (injected as a system message).
    ///   - conversationHistory: All messages for the current conversation.
    ///   - tools: Tool definitions used to estimate their token overhead.
    ///   - maxContextTokens: The provider's context window limit.
    ///   - responseReserve: Tokens to reserve for the model's reply.
    /// - Returns: A message array ready to pass to ``LLMProvider/sendMessage(messages:tools:config:)``.
    static func buildContext(
        systemPrompt: String,
        conversationHistory: [Message],
        tools: [ToolDefinition],
        maxContextTokens: Int,
        responseReserve: Int
    ) -> [Message] {
        // Estimate overhead from tools and system prompt.
        let systemTokens = systemPrompt.isEmpty ? 0 : estimateTokens(systemPrompt) + 4
        let toolTokens = tools.reduce(0) { acc, t in
            acc + estimateTokens(t.name) + estimateTokens(t.description) + estimateTokens(t.parametersSchema) + 8
        }
        let overhead = systemTokens + toolTokens + 8  // +8 for message structure

        let historyBudget = maxContextTokens - overhead - responseReserve

        let trimmed = trimHistory(
            messages: conversationHistory,
            maxTokens: historyBudget,
            reserveForResponse: 0  // Already accounted for above.
        )

        // Prepend system message if a prompt is provided.
        if !systemPrompt.isEmpty {
            let systemMessage = Message(
                conversationId: trimmed.first?.conversationId ?? "",
                role: .system,
                content: systemPrompt
            )
            return [systemMessage] + trimmed
        }
        return trimmed
    }
}
