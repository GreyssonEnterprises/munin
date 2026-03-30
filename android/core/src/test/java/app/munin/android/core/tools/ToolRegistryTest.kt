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

import app.munin.android.core.tools.calculator.CalculatorTool
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class ToolRegistryTest {
    private lateinit var registry: ToolRegistry

    @Before
    fun setUp() {
        registry = ToolRegistry()
    }

    @Test
    fun `register and retrieve tool`() {
        val calc = CalculatorTool()
        registry.register(calc)
        assertEquals(calc, registry.get("calculator"))
    }

    @Test
    fun `unknown tool returns null`() {
        assertNull(registry.get("nonexistent"))
    }

    @Test
    fun `allNames returns registered tool names`() {
        registry.register(CalculatorTool())
        assertTrue(registry.allNames().contains("calculator"))
    }

    @Test
    fun `count reflects registered tools`() {
        assertEquals(0, registry.count)
        registry.register(CalculatorTool())
        assertEquals(1, registry.count)
    }

    @Test
    fun `toolDefinitions generates valid definitions`() {
        registry.register(CalculatorTool())
        val defs = registry.toolDefinitions()
        assertEquals(1, defs.size)
        assertEquals("calculator", defs[0].name)
        assertNotNull(defs[0].parameters)
    }

    @Test
    fun `execute unknown tool returns error`() = runTest {
        val result = registry.execute("nonexistent", "{}")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("nonexistent"))
    }

    @Test
    fun `execute delegates to registered tool`() = runTest {
        registry.register(CalculatorTool())
        val result = registry.execute("calculator", """{"expression": "2+2"}""")
        assertEquals("4", result)
    }
}
