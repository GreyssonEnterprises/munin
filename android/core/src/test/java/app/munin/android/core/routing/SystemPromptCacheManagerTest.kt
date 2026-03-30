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
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class SystemPromptCacheManagerTest {

    private lateinit var cacheManager: SystemPromptCacheManager

    @Before
    fun setUp() {
        cacheManager = SystemPromptCacheManager()
    }

    // --- Provider-specific cache hints ---

    @Test
    fun `google returns prompt with automatic cache hint`() {
        val result = cacheManager.prepareSystemPrompt("You are Munin.", ProviderType.GOOGLE)
        assertEquals("You are Munin.", result.prompt)
        assertEquals("automatic", result.cacheMetadata["cache_strategy"])
    }

    @Test
    fun `anthropic returns prompt with ephemeral cache hint`() {
        val result = cacheManager.prepareSystemPrompt("You are Munin.", ProviderType.ANTHROPIC)
        assertEquals("You are Munin.", result.prompt)
        assertEquals("ephemeral", result.cacheMetadata["cache_control"])
    }

    @Test
    fun `openai returns prompt with prefix match hint`() {
        val result = cacheManager.prepareSystemPrompt("You are Munin.", ProviderType.OPENAI)
        assertEquals("You are Munin.", result.prompt)
        assertEquals("prefix_match", result.cacheMetadata["cache_strategy"])
    }

    // --- Cache stats tracking ---

    @Test
    fun `cache stats tracking`() {
        cacheManager.recordCacheHit(ProviderType.OPENAI)
        cacheManager.recordCacheHit(ProviderType.OPENAI)
        cacheManager.recordCacheMiss(ProviderType.OPENAI)

        val stats = cacheManager.getCacheStats()
        val openaiStats = stats[ProviderType.OPENAI]!!
        assertEquals(2L, openaiStats.hits)
        assertEquals(1L, openaiStats.misses)
    }

    @Test
    fun `hit rate calculation`() {
        cacheManager.recordCacheHit(ProviderType.GOOGLE)
        cacheManager.recordCacheHit(ProviderType.GOOGLE)
        cacheManager.recordCacheHit(ProviderType.GOOGLE)
        cacheManager.recordCacheMiss(ProviderType.GOOGLE)

        val stats = cacheManager.getCacheStats()
        val googleStats = stats[ProviderType.GOOGLE]!!
        assertEquals(0.75, googleStats.hitRate, 0.001)
    }

    @Test
    fun `empty stats returns zero hit rate`() {
        val stats = cacheManager.getCacheStats()
        assertTrue(stats.isEmpty())

        // Also verify a fresh CacheStats gives 0.0
        val emptyStats = CacheStats(hits = 0, misses = 0)
        assertEquals(0.0, emptyStats.hitRate, 0.001)
    }
}
