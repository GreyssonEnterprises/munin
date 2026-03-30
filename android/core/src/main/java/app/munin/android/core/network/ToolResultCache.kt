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

package app.munin.android.core.network

import java.util.concurrent.ConcurrentHashMap

/// Caches tool results for offline use. Mirrors iOS ToolResultCache.
class ToolResultCache(
    private val maxEntries: Int = 100,
) {
    data class CachedResult(
        val toolName: String,
        val arguments: String,
        val result: String,
        val cachedAt: Long = System.currentTimeMillis(),
    )

    private val cache = ConcurrentHashMap<String, CachedResult>()

    /// Cache a tool result.
    fun put(toolName: String, arguments: String, result: String) {
        val key = "$toolName:$arguments"
        if (cache.size >= maxEntries) {
            // Evict oldest entry
            val oldest = cache.entries.minByOrNull { it.value.cachedAt }
            oldest?.let { cache.remove(it.key) }
        }
        cache[key] = CachedResult(toolName, arguments, result)
    }

    /// Get a cached result, if available.
    fun get(toolName: String, arguments: String): String? {
        val key = "$toolName:$arguments"
        return cache[key]?.result
    }

    /// Clear the cache.
    fun clear() = cache.clear()

    /// Number of cached entries.
    val size: Int get() = cache.size
}
