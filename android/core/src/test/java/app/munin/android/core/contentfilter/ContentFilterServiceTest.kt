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

package app.munin.android.core.contentfilter

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class ContentFilterServiceTest {

    private lateinit var service: ContentFilterService

    @Before
    fun setup() {
        service = ContentFilterService()
    }

    @Test
    fun `filterInput allows clean text`() {
        val result = service.filterInput("What's the weather today?")
        assertTrue(result is FilterResult.Allowed)
    }

    @Test
    fun `filterInput redacts PII`() {
        val result = service.filterInput("My SSN: 123-45-6789")
        assertTrue(result is FilterResult.Modified)
    }

    @Test
    fun `filterOutput allows clean text`() {
        val result = service.filterOutput("The weather is sunny.")
        assertTrue(result is FilterResult.Allowed)
    }

    @Test
    fun `filterOutput redacts PII`() {
        val result = service.filterOutput("Your credit card 4111111111111111 is on file.")
        assertTrue(result is FilterResult.Modified)
    }

    @Test
    fun `FilterResult Allowed holds content`() {
        val result = FilterResult.Allowed("test")
        assertEquals("test", result.content)
    }

    @Test
    fun `FilterResult Blocked holds reason`() {
        val result = FilterResult.Blocked("policy violation")
        assertEquals("policy violation", result.reason)
    }

    @Test
    fun `FilterResult Modified holds original and filtered`() {
        val result = FilterResult.Modified("original", "filtered")
        assertEquals("original", result.original)
        assertEquals("filtered", result.filtered)
    }

    @Test
    fun `exhaustive when covers all FilterResult types`() {
        val results = listOf(
            FilterResult.Allowed("a"),
            FilterResult.Blocked("b"),
            FilterResult.Modified("c", "d"),
        )
        for (r in results) {
            val label = when (r) {
                is FilterResult.Allowed -> "allowed"
                is FilterResult.Blocked -> "blocked"
                is FilterResult.Modified -> "modified"
            }
            assertTrue(label.isNotEmpty())
        }
    }
}
