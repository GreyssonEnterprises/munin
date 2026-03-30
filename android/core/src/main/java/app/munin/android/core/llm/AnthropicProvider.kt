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

package app.munin.android.core.llm

import app.munin.android.core.storage.entity.MessageRole
import app.munin.android.core.tools.ToolDefinition
import io.ktor.client.HttpClient
import io.ktor.client.request.header
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsChannel
import io.ktor.http.ContentType
import io.ktor.http.contentType
import io.ktor.utils.io.ByteReadChannel
import io.ktor.utils.io.readUTF8Line
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put

/// Anthropic Claude LLM provider with SSE streaming.
class AnthropicProvider(
    private val httpClient: HttpClient,
    private val apiKey: String,
    private val baseUrl: String = "https://api.anthropic.com/v1",
    private val defaultModel: String = "claude-sonnet-4-5-20250514",
) : LLMProvider {

    private val json = Json { ignoreUnknownKeys = true }

    override fun sendMessage(
        messages: List<LLMMessage>,
        tools: List<ToolDefinition>,
        config: LLMRequestConfig,
    ): Flow<StreamChunk> = flow {
        val model = config.model ?: defaultModel
        val requestBody = buildRequestBody(messages, tools, config, model)

        val response = httpClient.post("$baseUrl/messages") {
            contentType(ContentType.Application.Json)
            header("x-api-key", apiKey)
            header("anthropic-version", "2023-06-01")
            setBody(requestBody)
        }

        val channel = response.bodyAsChannel()
        var currentToolCallId = ""
        var currentToolName = ""
        val toolArgBuffer = StringBuilder()
        var inToolUse = false

        while (!channel.isClosedForRead) {
            val line = channel.readUTF8Line() ?: continue
            if (!line.startsWith("data: ")) continue

            val data = line.removePrefix("data: ").trim()
            if (data.isEmpty()) continue

            try {
                val event = json.parseToJsonElement(data).jsonObject
                val type = event["type"]?.jsonPrimitive?.content ?: continue

                when (type) {
                    "content_block_start" -> {
                        val contentBlock = event["content_block"]?.jsonObject ?: continue
                        when (contentBlock["type"]?.jsonPrimitive?.content) {
                            "tool_use" -> {
                                inToolUse = true
                                currentToolCallId = contentBlock["id"]?.jsonPrimitive?.content ?: ""
                                currentToolName = contentBlock["name"]?.jsonPrimitive?.content ?: ""
                                toolArgBuffer.clear()
                            }
                        }
                    }
                    "content_block_delta" -> {
                        val delta = event["delta"]?.jsonObject ?: continue
                        when (delta["type"]?.jsonPrimitive?.content) {
                            "text_delta" -> {
                                val text = delta["text"]?.jsonPrimitive?.content
                                if (text != null) emit(StreamChunk.Text(text))
                            }
                            "input_json_delta" -> {
                                val partial = delta["partial_json"]?.jsonPrimitive?.content
                                if (partial != null) toolArgBuffer.append(partial)
                            }
                        }
                    }
                    "content_block_stop" -> {
                        if (inToolUse) {
                            emit(StreamChunk.ToolCall(
                                id = currentToolCallId,
                                name = currentToolName,
                                arguments = toolArgBuffer.toString(),
                            ))
                            inToolUse = false
                        }
                    }
                    "message_stop" -> {
                        emit(StreamChunk.Finished)
                    }
                    "error" -> {
                        val error = event["error"]?.jsonObject
                        val message = error?.get("message")?.jsonPrimitive?.content ?: "Unknown error"
                        emit(StreamChunk.Error(RuntimeException(message)))
                    }
                }
            } catch (e: Exception) {
                // Skip malformed SSE events
            }
        }
    }

    override suspend fun listModels(): List<LLMModel> {
        return listOf(
            LLMModel("claude-opus-4-5-20250514", "Claude Opus 4.5", 200_000),
            LLMModel("claude-sonnet-4-5-20250514", "Claude Sonnet 4.5", 200_000),
            LLMModel("claude-haiku-4-5-20251001", "Claude Haiku 4.5", 200_000),
        )
    }

    private fun buildRequestBody(
        messages: List<LLMMessage>,
        tools: List<ToolDefinition>,
        config: LLMRequestConfig,
        model: String,
    ): String {
        val body = buildJsonObject {
            put("model", model)
            put("stream", true)
            put("max_tokens", config.maxTokens)
            put("temperature", config.temperature)

            if (config.systemPrompt != null) {
                put("system", config.systemPrompt)
            }

            put("messages", buildJsonArray {
                for (msg in messages) {
                    when (msg.role) {
                        MessageRole.SYSTEM -> {} // handled above
                        MessageRole.TOOL -> {
                            add(buildJsonObject {
                                put("role", "user")
                                put("content", buildJsonArray {
                                    add(buildJsonObject {
                                        put("type", "tool_result")
                                        put("tool_use_id", msg.toolCallId)
                                        put("content", msg.content ?: "")
                                    })
                                })
                            })
                        }
                        else -> {
                            add(buildJsonObject {
                                put("role", msg.role.value)
                                if (msg.content != null) {
                                    put("content", msg.content)
                                }
                            })
                        }
                    }
                }
            })

            if (tools.isNotEmpty()) {
                put("tools", buildJsonArray {
                    for (tool in tools) {
                        add(buildJsonObject {
                            put("name", tool.name)
                            put("description", tool.description)
                            put("input_schema", tool.parameters)
                        })
                    }
                })
            }
        }
        return body.toString()
    }

}
