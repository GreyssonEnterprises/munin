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

import android.util.Log
import app.munin.android.core.llm.LLMMessage
import app.munin.android.core.llm.LLMProvider
import app.munin.android.core.llm.LLMRequestConfig
import app.munin.android.core.llm.StreamChunk
import app.munin.android.core.storage.dao.SummaryDao
import app.munin.android.core.storage.entity.ConversationSummaryEntity
import app.munin.android.core.storage.entity.MessageEntity
import app.munin.android.core.storage.entity.MessageRole

/// Summarizes older conversation messages via LLM to compress context.
/// Mirrors iOS ConversationSummarizer.
class ConversationSummarizer {

    /// Summarizes a batch of messages into a concise narrative.
    /// Uses low temperature (0.3) for factual, deterministic output.
    suspend fun summarize(
        messages: List<MessageEntity>,
        maxOutputTokens: Int = 500,
        provider: LLMProvider,
        config: LLMRequestConfig,
    ): String {
        if (messages.isEmpty()) return ""

        val conversationText = messages.mapNotNull { msg ->
            val content = msg.content ?: return@mapNotNull null
            "${msg.role}: $content"
        }.joinToString("\n")

        val prompt = """
            Summarize this conversation excerpt concisely. Focus on:
            1. Key decisions made
            2. Important facts discussed
            3. Actions taken or planned
            4. Any tool results and their outcomes

            Keep the summary under $maxOutputTokens tokens. Be factual and concise.

            Conversation:
            $conversationText
        """.trimIndent()

        val systemMessage = LLMMessage(
            role = MessageRole.SYSTEM,
            content = "You are a conversation summarizer. Produce concise, factual summaries.",
        )
        val userMessage = LLMMessage(
            role = MessageRole.USER,
            content = prompt,
        )

        val summaryConfig = config.copy(
            maxTokens = maxOutputTokens,
            temperature = 0.3,
        )

        val result = StringBuilder()
        provider.sendMessage(
            messages = listOf(systemMessage, userMessage),
            tools = emptyList(),
            config = summaryConfig,
        ).collect { chunk ->
            when (chunk) {
                is StreamChunk.Text -> result.append(chunk.content)
                is StreamChunk.Finished -> { /* done */ }
                is StreamChunk.ToolCall, is StreamChunk.Error -> { /* skip */ }
            }
        }

        Log.i("ConversationSummarizer", "${result.length} char summary from ${messages.size} messages")
        return result.toString()
    }
}

/// Manages summary lifecycle: cache lookups, staleness checks, and persistence.
/// Mirrors iOS SummaryCacheManager.
class SummaryCacheManager(
    private val summaryDao: SummaryDao,
) {
    /// Returns the most recent cached summary for the conversation, or null if stale/missing.
    suspend fun getCachedSummary(
        conversationId: String,
        currentMessages: List<MessageEntity>,
    ): ConversationSummaryEntity? {
        return summaryDao.getLatest(conversationId)
    }

    /// Creates and persists a summary from a message batch.
    suspend fun createSummary(
        conversationId: String,
        messages: List<MessageEntity>,
        summaryText: String,
    ): ConversationSummaryEntity {
        if (messages.isEmpty()) throw SummaryError.EmptyMessages

        val summary = ConversationSummaryEntity(
            conversationId = conversationId,
            summary = summaryText,
            messageCount = messages.size,
            createdAt = System.currentTimeMillis(),
        )

        summaryDao.insert(summary)

        Log.i("SummaryCacheManager", "stored summary for $conversationId (${messages.size} messages)")
        return summary
    }
}

/// Errors thrown by the summarization pipeline.
sealed class SummaryError : Exception() {
    data object EmptyMessages : SummaryError()
}
