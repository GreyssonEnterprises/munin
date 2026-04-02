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

package app.munin.android.core.tools

import android.util.Log
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject

/// Registry of available tools. Mirrors iOS ToolRegistry.
class ToolRegistry {
    private val tools = mutableMapOf<String, AgentTool>()
    private val json = Json { ignoreUnknownKeys = true }

    /// Register a tool. Replaces any existing tool with the same name.
    fun register(tool: AgentTool) {
        tools[tool.name] = tool
    }

    /// Look up a tool by name.
    fun get(name: String): AgentTool? = tools[name]

    /// Get all registered tool names.
    fun allNames(): Set<String> = tools.keys.toSet()

    /// Generate ToolDefinition list for LLM provider calls.
    /// Skips tools with malformed parameter schemas instead of crashing.
    fun toolDefinitions(): List<ToolDefinition> {
        return tools.values.mapNotNull { tool ->
            try {
                ToolDefinition(
                    name = tool.name,
                    description = tool.description,
                    parameters = json.decodeFromString<JsonObject>(tool.parametersSchema),
                )
            } catch (e: Exception) {
                Log.w("ToolRegistry", "Skipping malformed tool: ${tool.name}", e)
                null
            }
        }
    }

    /// Execute a tool by name with JSON arguments.
    suspend fun execute(name: String, arguments: String): String {
        val tool = tools[name]
            ?: return "Error: Unknown tool '$name'"
        return tool.execute(arguments)
    }

    /// Number of registered tools.
    val count: Int get() = tools.size
}
