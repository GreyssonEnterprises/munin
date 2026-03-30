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

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class RateLimiterTest {
    private lateinit var limiter: RateLimiter

    @Before
    fun setUp() {
        limiter = RateLimiter(maxCalls = 3, windowMs = 60_000L)
    }

    @Test
    fun `allows calls within limit`() {
        assertTrue(limiter.tryAcquire("test"))
        assertTrue(limiter.tryAcquire("test"))
        assertTrue(limiter.tryAcquire("test"))
    }

    @Test
    fun `rejects calls exceeding limit`() {
        repeat(3) { limiter.tryAcquire("test") }
        assertFalse(limiter.tryAcquire("test"))
    }

    @Test
    fun `remaining calls decrements`() {
        assertEquals(3, limiter.remainingCalls("test"))
        limiter.tryAcquire("test")
        assertEquals(2, limiter.remainingCalls("test"))
    }

    @Test
    fun `different tools have separate limits`() {
        repeat(3) { limiter.tryAcquire("tool_a") }
        assertTrue(limiter.tryAcquire("tool_b"))
    }

    @Test
    fun `reset clears specific tool`() {
        repeat(3) { limiter.tryAcquire("test") }
        limiter.reset("test")
        assertTrue(limiter.tryAcquire("test"))
    }

    @Test
    fun `resetAll clears all tools`() {
        repeat(3) { limiter.tryAcquire("tool_a") }
        repeat(3) { limiter.tryAcquire("tool_b") }
        limiter.resetAll()
        assertTrue(limiter.tryAcquire("tool_a"))
        assertTrue(limiter.tryAcquire("tool_b"))
    }
}
