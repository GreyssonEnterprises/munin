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

package app.munin.android.core.tools.websearch

import app.munin.android.core.tools.AgentTool
import io.ktor.client.HttpClient
import kotlinx.coroutines.CancellationException
import io.ktor.client.request.get
import io.ktor.client.request.parameter
import io.ktor.client.statement.bodyAsText
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/// Web search tool using DuckDuckGo instant answer API.
/// Mirrors iOS WebSearchTool approach.
class WebSearchTool(
    private val httpClient: HttpClient,
) : AgentTool {
    override val name = "web_search"
    override val description = "Search the web for current information. Returns relevant search results."
    override val parametersSchema = """
        {
            "type": "object",
            "properties": {
                "query": {
                    "type": "string",
                    "description": "The search query"
                }
            },
            "required": ["query"]
        }
    """.trimIndent()

    private val json = Json { ignoreUnknownKeys = true }

    override suspend fun execute(arguments: String): String {
        return try {
            val args = json.parseToJsonElement(arguments).jsonObject
            val query = args["query"]?.jsonPrimitive?.content
                ?: return "Error: Missing 'query' parameter"

            val sanitizedQuery = query.take(500).trim()
            if (sanitizedQuery.isBlank()) return "Error: Empty search query"

            search(sanitizedQuery)
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            "Error: Search failed - ${e.message}"
        }
    }

    private suspend fun search(query: String): String {
        val response = httpClient.get("https://api.duckduckgo.com/") {
            parameter("q", query)
            parameter("format", "json")
            parameter("no_html", "1")
            parameter("skip_disambig", "1")
        }

        val body = response.bodyAsText()
        val result = json.parseToJsonElement(body).jsonObject

        val parts = mutableListOf<String>()

        // Abstract/instant answer
        val abstract = result["Abstract"]?.jsonPrimitive?.content
        if (!abstract.isNullOrBlank()) {
            parts.add("Summary: $abstract")
            val source = result["AbstractSource"]?.jsonPrimitive?.content
            val url = result["AbstractURL"]?.jsonPrimitive?.content
            if (source != null) parts.add("Source: $source ($url)")
        }

        // Related topics
        val relatedTopics = result["RelatedTopics"]?.jsonArray
        if (relatedTopics != null) {
            val topics = relatedTopics
                .mapNotNull { it.jsonObject["Text"]?.jsonPrimitive?.content }
                .take(5)
            if (topics.isNotEmpty()) {
                parts.add("\nRelated results:")
                topics.forEachIndexed { i, topic ->
                    parts.add("${i + 1}. $topic")
                }
            }
        }

        return if (parts.isEmpty()) {
            "No results found for '$query'. Try rephrasing your search."
        } else {
            parts.joinToString("\n")
        }
    }
}
