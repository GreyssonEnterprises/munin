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

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test

class ToolResultCacheTest {

    private lateinit var cache: ToolResultCache

    @Before
    fun setup() {
        cache = ToolResultCache(maxEntries = 3)
    }

    @Test
    fun `starts empty`() {
        assertEquals(0, cache.size)
    }

    @Test
    fun `put and get returns cached result`() {
        cache.put("calculator", "{\"expression\":\"1+1\"}", "2")
        val result = cache.get("calculator", "{\"expression\":\"1+1\"}")
        assertEquals("2", result)
    }

    @Test
    fun `get returns null for unknown key`() {
        assertNull(cache.get("unknown", "args"))
    }

    @Test
    fun `evicts oldest when at capacity`() {
        cache.put("tool1", "a", "result1")
        cache.put("tool2", "b", "result2")
        cache.put("tool3", "c", "result3")
        assertEquals(3, cache.size)

        // Adding 4th should evict oldest
        cache.put("tool4", "d", "result4")
        assertEquals(3, cache.size)

        // tool4 should be there
        assertNotNull(cache.get("tool4", "d"))
    }

    @Test
    fun `clear removes all entries`() {
        cache.put("tool1", "a", "r1")
        cache.put("tool2", "b", "r2")
        cache.clear()
        assertEquals(0, cache.size)
    }

    @Test
    fun `same tool different args are separate entries`() {
        cache.put("calc", "1+1", "2")
        cache.put("calc", "2+2", "4")
        assertEquals(2, cache.size)
        assertEquals("2", cache.get("calc", "1+1"))
        assertEquals("4", cache.get("calc", "2+2"))
    }

    @Test
    fun `overwrite existing entry`() {
        cache.put("tool", "args", "old")
        cache.put("tool", "args", "new")
        assertEquals("new", cache.get("tool", "args"))
    }
}
