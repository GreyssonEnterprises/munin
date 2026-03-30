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

class LocalContentFilterTest {

    private lateinit var filter: LocalContentFilter

    @Before
    fun setup() {
        filter = LocalContentFilter()
    }

    @Test
    fun `allows normal text`() {
        val result = filter.filter("Hello, how are you?")
        assertTrue(result is FilterResult.Allowed)
        assertEquals("Hello, how are you?", (result as FilterResult.Allowed).content)
    }

    @Test
    fun `redacts SSN pattern`() {
        val result = filter.filter("My SSN: 123-45-6789")
        assertTrue(result is FilterResult.Modified)
        val modified = result as FilterResult.Modified
        assertTrue(modified.filtered.contains("[REDACTED]"))
    }

    @Test
    fun `redacts social security number text`() {
        val result = filter.filter("social security 123456789")
        assertTrue(result is FilterResult.Modified)
    }

    @Test
    fun `redacts credit card pattern`() {
        val result = filter.filter("My credit card: 4111-1111-1111-1111")
        assertTrue(result is FilterResult.Modified)
        val modified = result as FilterResult.Modified
        assertTrue(modified.filtered.contains("[REDACTED]"))
    }

    @Test
    fun `redacts CC with spaces`() {
        val result = filter.filter("cc 4111 1111 1111 1111")
        assertTrue(result is FilterResult.Modified)
    }

    @Test
    fun `preserves original in Modified result`() {
        val original = "My SSN: 123-45-6789"
        val result = filter.filter(original)
        assertTrue(result is FilterResult.Modified)
        assertEquals(original, (result as FilterResult.Modified).original)
    }

    @Test
    fun `case insensitive matching`() {
        val result = filter.filter("my SSN: 123-45-6789")
        assertTrue(result is FilterResult.Modified)
    }
}
