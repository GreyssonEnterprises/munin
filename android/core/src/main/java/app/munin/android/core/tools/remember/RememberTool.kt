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

package app.munin.android.core.tools.remember

import app.munin.android.core.storage.dao.MemoryDao
import app.munin.android.core.storage.entity.MemoryEntity
import app.munin.android.core.storage.entity.MemoryType
import app.munin.android.core.tools.AgentTool
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.util.UUID

/// Tool for explicit memory creation by user request.
/// Mirrors iOS RememberTool.
class RememberTool(
    private val memoryDao: MemoryDao,
    private val conversationId: String? = null,
) : AgentTool {
    override val name = "remember"
    override val description = "Store a piece of information in long-term memory. Use when the user explicitly asks you to remember something."
    override val parametersSchema = """
        {
            "type": "object",
            "properties": {
                "content": {
                    "type": "string",
                    "description": "The information to remember"
                },
                "type": {
                    "type": "string",
                    "enum": ["personal", "preference", "relationship", "event", "procedure", "commitment", "technical", "general"],
                    "description": "The category of information"
                }
            },
            "required": ["content"]
        }
    """.trimIndent()

    private val json = Json { ignoreUnknownKeys = true }

    override suspend fun execute(arguments: String): String {
        return try {
            val args = json.parseToJsonElement(arguments).jsonObject
            val content = args["content"]?.jsonPrimitive?.content
                ?: return "Error: Missing 'content' parameter"
            val typeStr = args["type"]?.jsonPrimitive?.content ?: "general"

            val type = try {
                MemoryType.fromValue(typeStr)
            } catch (_: Exception) {
                MemoryType.GENERAL
            }

            val now = System.currentTimeMillis()
            val memory = MemoryEntity(
                id = UUID.randomUUID().toString(),
                type = type.value,
                content = content,
                sourceConversationId = conversationId,
                createdAt = now,
                lastAccessed = now,
                importance = 0.7, // User-requested memories start with higher importance
            )
            memoryDao.insert(memory)

            "Remembered: $content (category: ${type.value})"
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            "Error: Failed to store memory - ${e.message}"
        }
    }
}
