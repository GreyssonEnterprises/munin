/*
 * Copyright 2026 Munin Contributors
 * SPDX-License-Identifier: Apache-2.0
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

package app.munin.android.core.agent

import app.munin.android.core.llm.LLMMessage
import app.munin.android.core.storage.entity.MessageRole

/// Manages context window budget by trimming and prioritizing messages.
/// Mirrors iOS ContextManager.
class ContextManager(
    private val maxTokenBudget: Int = 8192,
    private val reservedForResponse: Int = 2048,
) {
    /// Estimate token count for a message (rough: ~4 chars per token).
    fun estimateTokens(content: String): Int {
        return (content.length / 4).coerceAtLeast(1)
    }

    /// Estimate total tokens for a list of messages.
    fun estimateTokens(messages: List<LLMMessage>): Int {
        return messages.sumOf { estimateTokens(it.content ?: "") + 4 } // +4 for role/format overhead
    }

    /// Trim messages to fit within token budget, preserving the most recent messages.
    /// Older messages are dropped first; once the budget is exhausted, all remaining
    /// older messages are discarded to maintain strict recency ordering.
    fun trimToFit(
        messages: List<LLMMessage>,
        systemPrompt: String? = null,
    ): List<LLMMessage> {
        val budget = maxTokenBudget - reservedForResponse
        val systemTokens = if (systemPrompt != null) estimateTokens(systemPrompt) + 4 else 0
        var remaining = budget - systemTokens

        if (remaining <= 0) return messages.takeLast(1)

        // Iterate from newest to oldest; stop when budget is exhausted
        val result = mutableListOf<LLMMessage>()

        for (msg in messages.reversed()) {
            val cost = estimateTokens(msg.content ?: "") + 4
            if (remaining - cost < 0) break // Budget exhausted — drop this and all older messages
            remaining -= cost
            result.add(0, msg)
        }

        // Always include at least the most recent message
        if (result.isEmpty() && messages.isNotEmpty()) {
            result.add(messages.last())
        }

        return result
    }
}
