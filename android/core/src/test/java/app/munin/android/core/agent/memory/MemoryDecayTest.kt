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

package app.munin.android.core.agent.memory

import app.munin.android.core.storage.entity.MemoryEntity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class MemoryDecayTest {
    private lateinit var decay: MemoryDecay
    private val now = System.currentTimeMillis()

    @Before
    fun setUp() {
        decay = MemoryDecay(DecayConfig(halfLifeDays = 30.0, minimumImportance = 0.1))
    }

    private fun makeMemory(
        importance: Double = 0.5,
        lastAccessed: Long = now,
        isVault: Boolean = false,
    ) = MemoryEntity(
        id = "test",
        type = "general",
        content = "test content",
        createdAt = now,
        lastAccessed = lastAccessed,
        importance = importance,
        isVault = isVault,
    )

    @Test
    fun `recently accessed memory retains full importance`() {
        val memory = makeMemory(importance = 0.8, lastAccessed = now)
        val decayed = decay.decayedImportance(memory, now)
        assertEquals(0.8, decayed, 0.01)
    }

    @Test
    fun `old memory decays in importance`() {
        val thirtyDaysAgo = now - (30L * 24 * 60 * 60 * 1000)
        val memory = makeMemory(importance = 1.0, lastAccessed = thirtyDaysAgo)
        val decayed = decay.decayedImportance(memory, now)
        // After one half-life, should be ~0.5
        assertEquals(0.5, decayed, 0.05)
    }

    @Test
    fun `vault memories never decay`() {
        val yearAgo = now - (365L * 24 * 60 * 60 * 1000)
        val memory = makeMemory(importance = 0.8, lastAccessed = yearAgo, isVault = true)
        val decayed = decay.decayedImportance(memory, now)
        assertEquals(0.8, decayed, 0.001)
    }

    @Test
    fun `decayed importance never goes below minimum`() {
        val longAgo = now - (365L * 24 * 60 * 60 * 1000)
        val memory = makeMemory(importance = 0.5, lastAccessed = longAgo)
        val decayed = decay.decayedImportance(memory, now)
        assertTrue(decayed >= 0.1)
    }

    @Test
    fun `boosted importance increases value`() {
        val boosted = decay.boostedImportance(0.5)
        assertTrue(boosted > 0.5)
    }

    @Test
    fun `boosted importance capped at max`() {
        val boosted = decay.boostedImportance(0.99)
        assertTrue(boosted <= 1.0)
    }

    @Test
    fun `shouldPrune returns false for fresh memory`() {
        val memory = makeMemory(importance = 0.5, lastAccessed = now)
        assertFalse(decay.shouldPrune(memory, now))
    }

    @Test
    fun `shouldPrune returns false for vault memory`() {
        val longAgo = now - (365L * 24 * 60 * 60 * 1000)
        val memory = makeMemory(importance = 0.1, lastAccessed = longAgo, isVault = true)
        assertFalse(decay.shouldPrune(memory, now))
    }
}
