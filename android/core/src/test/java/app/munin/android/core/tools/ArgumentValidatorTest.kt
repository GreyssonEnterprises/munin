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
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class ArgumentValidatorTest {
    private lateinit var validator: ArgumentValidator

    @Before
    fun setUp() {
        validator = ArgumentValidator()
    }

    @Test
    fun `valid JSON parses successfully`() {
        val result = validator.validate("""{"key": "value"}""")
        assertTrue(result.isSuccess)
    }

    @Test
    fun `invalid JSON returns failure`() {
        val result = validator.validate("not json")
        assertTrue(result.isFailure)
    }

    @Test
    fun `requireString extracts present key`() {
        val args = validator.validate("""{"name": "test"}""").getOrThrow()
        val result = validator.requireString(args, "name")
        assertEquals("test", result.getOrThrow())
    }

    @Test
    fun `requireString fails for missing key`() {
        val args = validator.validate("""{"other": "test"}""").getOrThrow()
        val result = validator.requireString(args, "name")
        assertTrue(result.isFailure)
    }

    @Test
    fun `optionalString returns value when present`() {
        val args = validator.validate("""{"name": "test"}""").getOrThrow()
        assertEquals("test", validator.optionalString(args, "name"))
    }

    @Test
    fun `optionalString returns null when absent`() {
        val args = validator.validate("""{"other": "test"}""").getOrThrow()
        assertNull(validator.optionalString(args, "name"))
    }

    @Test
    fun `sanitize truncates long strings`() {
        val long = "a".repeat(20_000)
        val result = validator.sanitize(long, maxLength = 100)
        assertEquals(100, result.length)
    }

    @Test
    fun `sanitize trims whitespace`() {
        assertEquals("hello", validator.sanitize("  hello  "))
    }
}
