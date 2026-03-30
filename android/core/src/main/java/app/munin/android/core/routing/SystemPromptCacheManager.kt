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

package app.munin.android.core.routing

import app.munin.android.core.llm.ProviderType

/// Tracks system prompt caching hints and statistics per provider.
class SystemPromptCacheManager {

    private val stats = mutableMapOf<ProviderType, MutableCacheStats>()

    /// Prepare a system prompt with provider-specific cache metadata hints.
    fun prepareSystemPrompt(systemPrompt: String, providerType: ProviderType): CachedPromptResult {
        val metadata = when (providerType) {
            ProviderType.GOOGLE -> mapOf("cache_strategy" to "automatic")
            ProviderType.ANTHROPIC -> mapOf("cache_control" to "ephemeral")
            ProviderType.OPENAI -> mapOf("cache_strategy" to "prefix_match")
            ProviderType.OPENROUTER -> mapOf("cache_strategy" to "passthrough")
            else -> emptyMap()
        }
        return CachedPromptResult(prompt = systemPrompt, cacheMetadata = metadata)
    }

    /// Record a cache hit for the given provider.
    fun recordCacheHit(providerType: ProviderType) {
        getOrCreateStats(providerType).hits++
    }

    /// Record a cache miss for the given provider.
    fun recordCacheMiss(providerType: ProviderType) {
        getOrCreateStats(providerType).misses++
    }

    /// Get a snapshot of cache statistics for all providers.
    fun getCacheStats(): Map<ProviderType, CacheStats> {
        return stats.mapValues { (_, mutable) ->
            CacheStats(hits = mutable.hits, misses = mutable.misses)
        }
    }

    private fun getOrCreateStats(providerType: ProviderType): MutableCacheStats {
        return stats.getOrPut(providerType) { MutableCacheStats() }
    }

    /// Internal mutable stats tracker.
    private class MutableCacheStats(
        var hits: Long = 0L,
        var misses: Long = 0L,
    )
}

/// The result of preparing a system prompt for caching.
data class CachedPromptResult(
    val prompt: String,
    val cacheMetadata: Map<String, String> = emptyMap(),
)

/// Immutable snapshot of cache hit/miss statistics.
data class CacheStats(
    val hits: Long,
    val misses: Long,
) {
    /// Cache hit rate as a value between 0.0 and 1.0.
    val hitRate: Double
        get() = if (hits + misses == 0L) 0.0 else hits.toDouble() / (hits + misses)
}
