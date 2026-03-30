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

import app.munin.android.core.agent.memory.MemoryFormatter
import app.munin.android.core.agent.memory.MemoryRetriever
import app.munin.android.core.contentfilter.ContentFilterService
import app.munin.android.core.contentfilter.FilterResult
import app.munin.android.core.llm.LLMMessage
import app.munin.android.core.llm.LLMProvider
import app.munin.android.core.llm.LLMRequestConfig
import app.munin.android.core.llm.LLMToolCall
import app.munin.android.core.llm.StreamChunk
import app.munin.android.core.spendingguard.SpendingDecision
import app.munin.android.core.spendingguard.SpendingGuard
import app.munin.android.core.storage.dao.ConversationDao
import app.munin.android.core.storage.dao.MessageDao
import app.munin.android.core.storage.entity.ConversationEntity
import app.munin.android.core.storage.entity.MessageEntity
import app.munin.android.core.storage.entity.MessageRole
import app.munin.android.core.llm.ProviderType
import app.munin.android.core.routing.ModelRouter
import app.munin.android.core.routing.RouteDecision
import app.munin.android.core.routing.SubscriptionTier
import app.munin.android.core.tools.ToolRegistry
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.util.UUID

/// Core agent loop that orchestrates LLM calls and tool execution.
/// Mirrors iOS AgentLoop (Swift actor). Uses coroutines for concurrency safety.
class AgentLoop(
    private val provider: LLMProvider,
    private val conversationDao: ConversationDao,
    private val messageDao: MessageDao,
    private val toolRegistry: ToolRegistry,
    private val contextManager: ContextManager = ContextManager(),
    private val systemPrompt: String = DEFAULT_SYSTEM_PROMPT,
    private val maxToolRounds: Int = 10,
    private val spendingGuard: SpendingGuard? = null,
    private val contentFilter: ContentFilterService? = null,
    private val memoryRetriever: MemoryRetriever? = null,
    private val memoryFormatter: MemoryFormatter? = null,
    private val modelRouter: ModelRouter? = null,
    private val subscriptionTier: SubscriptionTier = SubscriptionTier.BYOK,
    private val providerType: ProviderType = ProviderType.OPENAI,
) {
    companion object {
        const val DEFAULT_SYSTEM_PROMPT = "You are Munin, a helpful AI assistant on the user's phone. " +
            "You have access to tools that can interact with the device. " +
            "Be concise and helpful."
    }

    /// Process user input and stream the response.
    /// Handles the full loop: persist user message -> call LLM -> execute tools -> repeat.
    fun processInput(
        conversationId: String,
        userInput: String,
        config: LLMRequestConfig = LLMRequestConfig(),
    ): Flow<AgentEvent> = flow {
        // Ensure conversation exists
        ensureConversation(conversationId)

        // Spending guard check
        if (spendingGuard != null) {
            when (val decision = spendingGuard.canProceed(conversationId)) {
                is SpendingDecision.DailyLimitReached -> {
                    emit(AgentEvent.Error(RuntimeException("Daily spending limit reached (\$${decision.limit})")))
                    return@flow
                }
                is SpendingDecision.ConversationLimitReached -> {
                    emit(AgentEvent.Error(RuntimeException("Conversation spending limit reached (\$${decision.limit})")))
                    return@flow
                }
                is SpendingDecision.Allowed -> { /* proceed */ }
            }
        }

        // Content filter on user input
        val filteredInput = if (contentFilter != null) {
            when (val result = contentFilter.filterInput(userInput)) {
                is FilterResult.Blocked -> {
                    emit(AgentEvent.Error(RuntimeException("Input blocked: ${result.reason}")))
                    return@flow
                }
                is FilterResult.Modified -> result.filtered
                is FilterResult.Allowed -> result.content
            }
        } else {
            userInput
        }

        // Persist user message
        val userMessage = MessageEntity(
            id = UUID.randomUUID().toString(),
            conversationId = conversationId,
            role = MessageRole.USER.value,
            content = filteredInput,
            createdAt = System.currentTimeMillis(),
        )
        messageDao.insert(userMessage)
        emit(AgentEvent.UserMessagePersisted(userMessage.id))

        // Route to appropriate model if router is available
        val initialHistory = loadHistory(conversationId)
        val routeDecision: RouteDecision? = modelRouter?.route(
            query = filteredInput,
            tier = subscriptionTier,
            providerType = providerType,
            conversationMessageCount = initialHistory.size,
            hasAttachment = false,
        )
        if (routeDecision != null) {
            emit(AgentEvent.ModelSelected(
                model = routeDecision.model,
                complexity = routeDecision.complexity.name,
                reason = routeDecision.reason,
            ))
        }

        // Run the agent loop
        var round = 0
        while (round < maxToolRounds) {
            currentCoroutineContext().ensureActive()
            round++

            // Build context with memory injection
            val history = loadHistory(conversationId)
            val effectiveSystemPrompt = buildSystemPrompt(filteredInput)
            val trimmedHistory = contextManager.trimToFit(history, effectiveSystemPrompt)
            val tools = toolRegistry.toolDefinitions()
            val effectiveConfig = if (routeDecision != null) {
                config.copy(
                    systemPrompt = effectiveSystemPrompt,
                    model = routeDecision.model,
                    maxTokens = routeDecision.maxTokens,
                )
            } else {
                config.copy(systemPrompt = effectiveSystemPrompt)
            }

            // Stream from LLM
            val assistantContent = StringBuilder()
            val toolCalls = mutableListOf<PendingToolCall>()

            var streamError: Throwable? = null
            provider.sendMessage(trimmedHistory, tools, effectiveConfig).collect { chunk ->
                currentCoroutineContext().ensureActive()
                when (chunk) {
                    is StreamChunk.Text -> {
                        assistantContent.append(chunk.content)
                        emit(AgentEvent.TextDelta(chunk.content))
                    }
                    is StreamChunk.ToolCall -> {
                        toolCalls.add(PendingToolCall(chunk.id, chunk.name, chunk.arguments))
                    }
                    is StreamChunk.Finished -> {
                        // Will handle after collect
                    }
                    is StreamChunk.Error -> {
                        streamError = chunk.throwable
                    }
                }
            }
            val error = streamError
            if (error != null) {
                emit(AgentEvent.Error(error))
                return@flow
            }

            // Record token usage for spending guard (estimate: chars / 4 ≈ tokens)
            spendingGuard?.recordUsage(
                conversationId = conversationId,
                modelId = routeDecision?.model ?: config.model ?: "unknown",
                tokensIn = trimmedHistory.sumOf { (it.content?.length ?: 0) } / 4,
                tokensOut = assistantContent.length / 4,
            )

            // Filter assistant output before persisting (mirrors iOS AgentLoop)
            val rawContent = assistantContent.toString()
            val finalContent = if (rawContent.isNotBlank()) filterOutput(rawContent) else rawContent

            // Persist assistant message
            val assistantMessage = MessageEntity(
                id = UUID.randomUUID().toString(),
                conversationId = conversationId,
                role = MessageRole.ASSISTANT.value,
                content = finalContent.ifBlank { null },
                toolCalls = if (toolCalls.isNotEmpty()) serializeToolCalls(toolCalls) else null,
                createdAt = System.currentTimeMillis(),
            )
            messageDao.insert(assistantMessage)

            // If no tool calls, we're done
            if (toolCalls.isEmpty()) {
                emit(AgentEvent.Completed(assistantMessage.id))
                // Update conversation timestamp before exiting flow
                conversationDao.getById(conversationId)?.let { conv ->
                    conversationDao.update(conv.copy(updatedAt = System.currentTimeMillis()))
                }
                return@flow
            }

            // Execute tool calls and persist results
            emit(AgentEvent.ToolCallsDetected(toolCalls.map { it.name }))

            for (tc in toolCalls) {
                currentCoroutineContext().ensureActive()
                emit(AgentEvent.ToolExecuting(tc.name))

                val result = try {
                    toolRegistry.execute(tc.name, tc.arguments)
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    "Error: ${e.message}"
                }

                val toolMessage = MessageEntity(
                    id = UUID.randomUUID().toString(),
                    conversationId = conversationId,
                    role = MessageRole.TOOL.value,
                    content = result,
                    toolCallId = tc.id,
                    createdAt = System.currentTimeMillis(),
                )
                messageDao.insert(toolMessage)
                emit(AgentEvent.ToolResult(tc.name, result))
            }

            // Loop back for the next LLM call with tool results
        }

        if (round >= maxToolRounds) {
            emit(AgentEvent.Error(RuntimeException("Maximum tool rounds ($maxToolRounds) exceeded")))
        }

        // Update conversation timestamp
        conversationDao.getById(conversationId)?.let { conv ->
            conversationDao.update(conv.copy(updatedAt = System.currentTimeMillis()))
        }
    }

    /// Build system prompt with relevant memories injected.
    private suspend fun buildSystemPrompt(userInput: String): String {
        if (memoryRetriever == null || memoryFormatter == null) return systemPrompt

        val memories = memoryRetriever.retrieve(userInput, limit = 5)
        val vaultMemories = memoryRetriever.retrieveVault()
        val allMemories = (vaultMemories + memories).distinctBy { it.id }

        if (allMemories.isEmpty()) return systemPrompt

        val memorySection = memoryFormatter.format(allMemories)
        return "$systemPrompt\n\n$memorySection"
    }

    /// Filter assistant output through content filter.
    private fun filterOutput(text: String): String {
        if (contentFilter == null) return text
        return when (val result = contentFilter.filterOutput(text)) {
            is FilterResult.Blocked -> "[Content filtered: ${result.reason}]"
            is FilterResult.Modified -> result.filtered
            is FilterResult.Allowed -> result.content
        }
    }

    private suspend fun ensureConversation(conversationId: String) {
        if (conversationDao.getById(conversationId) == null) {
            conversationDao.insert(
                ConversationEntity(
                    id = conversationId,
                    createdAt = System.currentTimeMillis(),
                    updatedAt = System.currentTimeMillis(),
                )
            )
        }
    }

    private suspend fun loadHistory(conversationId: String): List<LLMMessage> {
        return messageDao.getByConversation(conversationId).map { entity ->
            LLMMessage(
                role = MessageRole.fromValue(entity.role),
                content = entity.content,
                toolCallId = entity.toolCallId,
                toolCalls = entity.toolCalls?.let { deserializeToolCalls(it) },
            )
        }
    }

    private val json = Json { ignoreUnknownKeys = true }

    private fun serializeToolCalls(calls: List<PendingToolCall>): String {
        val serializable = calls.map { SerializableToolCall(it.id, it.name, it.arguments) }
        return json.encodeToString(serializable)
    }

    private fun deserializeToolCalls(serialized: String): List<LLMToolCall> {
        return try {
            val calls = json.decodeFromString<List<SerializableToolCall>>(serialized)
            calls.map { LLMToolCall(it.id, it.name, it.arguments) }
        } catch (_: Exception) {
            // Fallback for legacy data using ::: and ||| delimiters
            serialized.split("|||").mapNotNull { entry ->
                val parts = entry.split("::", limit = 3)
                if (parts.size == 3) LLMToolCall(parts[0], parts[1], parts[2]) else null
            }
        }
    }

    @Serializable
    private data class SerializableToolCall(
        val id: String,
        val name: String,
        val arguments: String,
    )

    data class PendingToolCall(
        val id: String,
        val name: String,
        val arguments: String,
    )
}
