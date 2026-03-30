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
import io.ktor.client.request.get
import io.ktor.client.statement.bodyAsChannel
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.contentType
import io.ktor.utils.io.ByteReadChannel
import io.ktor.utils.io.readUTF8Line
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.add
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put

/// OpenAI-compatible LLM provider with SSE streaming.
class OpenAIProvider(
    private val httpClient: HttpClient,
    private val apiKey: String,
    private val baseUrl: String = "https://api.openai.com/v1",
    private val defaultModel: String = "gpt-4o",
) : LLMProvider {

    private val json = Json { ignoreUnknownKeys = true }

    override fun sendMessage(
        messages: List<LLMMessage>,
        tools: List<ToolDefinition>,
        config: LLMRequestConfig,
    ): Flow<StreamChunk> = flow {
        val model = config.model ?: defaultModel
        val requestBody = buildRequestBody(messages, tools, config, model)

        val response = httpClient.post("$baseUrl/chat/completions") {
            contentType(ContentType.Application.Json)
            header("Authorization", "Bearer $apiKey")
            setBody(requestBody)
        }

        val channel = response.bodyAsChannel()
        val toolCallBuffers = mutableMapOf<Int, ToolCallBuffer>()

        while (!channel.isClosedForRead) {
            val line = channel.readUTF8Line() ?: continue
            if (!line.startsWith("data: ")) continue

            val data = line.removePrefix("data: ").trim()
            if (data == "[DONE]") {
                // Emit any buffered tool calls
                toolCallBuffers.values.forEach { buffer ->
                    emit(StreamChunk.ToolCall(
                        id = buffer.id,
                        name = buffer.name,
                        arguments = buffer.arguments.toString(),
                    ))
                }
                emit(StreamChunk.Finished)
                break
            }

            try {
                val chunk = json.parseToJsonElement(data).jsonObject
                val choices = chunk["choices"]?.jsonArray ?: continue
                if (choices.isEmpty()) continue

                val delta = choices[0].jsonObject["delta"]?.jsonObject ?: continue

                // Text content
                val content = delta["content"]?.jsonPrimitive?.content
                if (content != null) {
                    emit(StreamChunk.Text(content))
                }

                // Tool calls (streamed incrementally)
                val toolCalls = delta["tool_calls"]?.jsonArray
                if (toolCalls != null) {
                    for (tc in toolCalls) {
                        val tcObj = tc.jsonObject
                        val index = tcObj["index"]?.jsonPrimitive?.int ?: 0
                        val buffer = toolCallBuffers.getOrPut(index) { ToolCallBuffer() }

                        tcObj["id"]?.jsonPrimitive?.content?.let { buffer.id = it }
                        tcObj["function"]?.jsonObject?.let { fn ->
                            fn["name"]?.jsonPrimitive?.content?.let { buffer.name = it }
                            fn["arguments"]?.jsonPrimitive?.content?.let { buffer.arguments.append(it) }
                        }
                    }
                }
            } catch (e: Exception) {
                // Skip malformed SSE chunks
            }
        }
    }

    override suspend fun listModels(): List<LLMModel> {
        val response = httpClient.get("$baseUrl/models") {
            header("Authorization", "Bearer $apiKey")
        }
        val body = json.parseToJsonElement(response.bodyAsText()).jsonObject
        val data = body["data"]?.jsonArray ?: return emptyList()

        return data.mapNotNull { item ->
            val obj = item.jsonObject
            val id = obj["id"]?.jsonPrimitive?.content ?: return@mapNotNull null
            LLMModel(id = id, name = id)
        }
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

            put("messages", buildJsonArray {
                if (config.systemPrompt != null) {
                    add(buildJsonObject {
                        put("role", "system")
                        put("content", config.systemPrompt)
                    })
                }
                for (msg in messages) {
                    add(buildJsonObject {
                        put("role", msg.role.value)
                        if (msg.content != null) put("content", msg.content)
                        if (msg.toolCallId != null) put("tool_call_id", msg.toolCallId)
                        if (msg.toolCalls != null) {
                            put("tool_calls", buildJsonArray {
                                for (tc in msg.toolCalls) {
                                    add(buildJsonObject {
                                        put("id", tc.id)
                                        put("type", "function")
                                        put("function", buildJsonObject {
                                            put("name", tc.name)
                                            put("arguments", tc.arguments)
                                        })
                                    })
                                }
                            })
                        }
                    })
                }
            })

            if (tools.isNotEmpty()) {
                put("tools", buildJsonArray {
                    for (tool in tools) {
                        add(buildJsonObject {
                            put("type", "function")
                            put("function", buildJsonObject {
                                put("name", tool.name)
                                put("description", tool.description)
                                put("parameters", tool.parameters)
                            })
                        })
                    }
                })
            }
        }
        return body.toString()
    }

    private data class ToolCallBuffer(
        var id: String = "",
        var name: String = "",
        var arguments: StringBuilder = StringBuilder(),
    )
}
