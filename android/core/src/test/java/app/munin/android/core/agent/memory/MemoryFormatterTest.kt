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
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class MemoryFormatterTest {
    private lateinit var formatter: MemoryFormatter
    private val now = System.currentTimeMillis()

    @Before
    fun setUp() {
        formatter = MemoryFormatter()
    }

    private fun makeMemory(type: String, content: String) = MemoryEntity(
        id = "test_${content.hashCode()}",
        type = type,
        content = content,
        createdAt = now,
        lastAccessed = now,
    )

    @Test
    fun `format returns empty string for no memories`() {
        assertEquals("", formatter.format(emptyList()))
    }

    @Test
    fun `format includes memory content`() {
        val memories = listOf(makeMemory("personal", "User's name is Alice"))
        val result = formatter.format(memories)
        assertTrue(result.contains("User's name is Alice"))
    }

    @Test
    fun `format groups by type`() {
        val memories = listOf(
            makeMemory("personal", "Name is Alice"),
            makeMemory("preference", "Prefers dark mode"),
        )
        val result = formatter.format(memories)
        assertTrue(result.contains("Personal Information"))
        assertTrue(result.contains("Preferences"))
    }

    @Test
    fun `estimateTokens returns positive for non-empty memories`() {
        val memories = listOf(makeMemory("general", "Some fact"))
        assertTrue(formatter.estimateTokens(memories) > 0)
    }
}
