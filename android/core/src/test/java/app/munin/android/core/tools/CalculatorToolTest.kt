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
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class CalculatorToolTest {
    private lateinit var calculator: CalculatorTool

    @Before
    fun setUp() {
        calculator = CalculatorTool()
    }

    // --- Basic arithmetic ---

    @Test
    fun `addition`() {
        assertEquals(5.0, calculator.evaluate("2 + 3"), 0.001)
    }

    @Test
    fun `subtraction`() {
        assertEquals(7.0, calculator.evaluate("10 - 3"), 0.001)
    }

    @Test
    fun `multiplication`() {
        assertEquals(12.0, calculator.evaluate("3 * 4"), 0.001)
    }

    @Test
    fun `division`() {
        assertEquals(2.5, calculator.evaluate("5 / 2"), 0.001)
    }

    @Test
    fun `modulo`() {
        assertEquals(1.0, calculator.evaluate("7 % 3"), 0.001)
    }

    // --- Operator precedence ---

    @Test
    fun `multiplication before addition`() {
        assertEquals(14.0, calculator.evaluate("2 + 3 * 4"), 0.001)
    }

    @Test
    fun `complex precedence`() {
        assertEquals(11.0, calculator.evaluate("2 + 3 * 4 - 1 / 1"), 0.001)
    }

    // --- Parentheses ---

    @Test
    fun `parentheses override precedence`() {
        assertEquals(20.0, calculator.evaluate("(2 + 3) * 4"), 0.001)
    }

    @Test
    fun `nested parentheses`() {
        assertEquals(14.0, calculator.evaluate("((2 + 3) + 2) * 2"), 0.001)
    }

    // --- Powers ---

    @Test
    fun `exponentiation`() {
        assertEquals(8.0, calculator.evaluate("2 ^ 3"), 0.001)
    }

    // --- Unary minus ---

    @Test
    fun `negative number`() {
        assertEquals(-5.0, calculator.evaluate("-5"), 0.001)
    }

    @Test
    fun `negative in expression`() {
        assertEquals(-2.0, calculator.evaluate("-5 + 3"), 0.001)
    }

    // --- Functions ---

    @Test
    fun `sqrt function`() {
        assertEquals(3.0, calculator.evaluate("sqrt(9)"), 0.001)
    }

    @Test
    fun `abs function`() {
        assertEquals(5.0, calculator.evaluate("abs(-5)"), 0.001)
    }

    @Test
    fun `ceil function`() {
        assertEquals(4.0, calculator.evaluate("ceil(3.2)"), 0.001)
    }

    @Test
    fun `floor function`() {
        assertEquals(3.0, calculator.evaluate("floor(3.9)"), 0.001)
    }

    @Test
    fun `round function`() {
        assertEquals(4.0, calculator.evaluate("round(3.6)"), 0.001)
    }

    @Test
    fun `sin function`() {
        assertEquals(0.0, calculator.evaluate("sin(0)"), 0.001)
    }

    @Test
    fun `cos function`() {
        assertEquals(1.0, calculator.evaluate("cos(0)"), 0.001)
    }

    @Test
    fun `log function`() {
        assertEquals(2.0, calculator.evaluate("log(100)"), 0.001)
    }

    @Test
    fun `ln function`() {
        assertEquals(1.0, calculator.evaluate("ln(e)"), 0.001)
    }

    // --- Constants ---

    @Test
    fun `pi constant`() {
        assertEquals(Math.PI, calculator.evaluate("pi"), 0.001)
    }

    @Test
    fun `e constant`() {
        assertEquals(Math.E, calculator.evaluate("e"), 0.001)
    }

    // --- Error handling ---

    @Test
    fun `division by zero returns error`() = runTest {
        val result = calculator.execute("""{"expression": "1/0"}""")
        assertTrue(result.contains("Error"))
    }

    @Test
    fun `sqrt of negative returns error`() = runTest {
        val result = calculator.execute("""{"expression": "sqrt(-1)"}""")
        assertTrue(result.contains("Error"))
    }

    @Test
    fun `invalid expression returns error`() = runTest {
        val result = calculator.execute("""{"expression": "2 +"}""")
        assertTrue(result.contains("Error"))
    }

    @Test
    fun `missing parameter returns error`() = runTest {
        val result = calculator.execute("""{}""")
        assertTrue(result.contains("Error"))
    }

    // --- Execute via JSON args ---

    @Test
    fun `execute returns integer string for whole numbers`() = runTest {
        val result = calculator.execute("""{"expression": "2 + 3"}""")
        assertEquals("5", result)
    }

    @Test
    fun `execute returns decimal for fractional results`() = runTest {
        val result = calculator.execute("""{"expression": "1 / 3"}""")
        assertTrue(result.startsWith("0.333"))
    }
}
