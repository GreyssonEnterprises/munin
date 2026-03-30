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

package app.munin.android.core.tools.calculator

import app.munin.android.core.tools.AgentTool
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.ln
import kotlin.math.log10
import kotlin.math.pow
import kotlin.math.round
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tan

/// Safe math expression evaluator. Mirrors iOS CalculatorTool.
/// Handles: basic arithmetic, parentheses, operator precedence, functions, division by zero.
class CalculatorTool : AgentTool {
    override val name = "calculator"
    override val description = "Evaluate mathematical expressions. Supports +, -, *, /, ^, parentheses, and functions (sqrt, sin, cos, tan, log, ln, abs, ceil, floor, round)."
    override val parametersSchema = """
        {
            "type": "object",
            "properties": {
                "expression": {
                    "type": "string",
                    "description": "The mathematical expression to evaluate"
                }
            },
            "required": ["expression"]
        }
    """.trimIndent()

    private val json = Json { ignoreUnknownKeys = true }

    override suspend fun execute(arguments: String): String {
        return try {
            val args = json.parseToJsonElement(arguments).jsonObject
            val expression = args["expression"]?.jsonPrimitive?.content
                ?: return "Error: Missing 'expression' parameter"
            val result = evaluate(expression)
            if (result == result.toLong().toDouble()) {
                result.toLong().toString()
            } else {
                result.toString()
            }
        } catch (e: ArithmeticException) {
            "Error: ${e.message}"
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            "Error: Invalid expression - ${e.message}"
        }
    }

    /// Parse and evaluate a math expression using recursive descent.
    fun evaluate(expression: String): Double {
        val tokens = tokenize(expression)
        val parser = Parser(tokens)
        val result = parser.parseExpression()
        if (parser.hasMore()) {
            throw IllegalArgumentException("Unexpected token: ${parser.peek()}")
        }
        return result
    }

    private fun tokenize(expression: String): List<Token> {
        val tokens = mutableListOf<Token>()
        var i = 0
        val expr = expression.replace(" ", "")

        while (i < expr.length) {
            val c = expr[i]
            when {
                c.isDigit() || c == '.' -> {
                    val start = i
                    while (i < expr.length && (expr[i].isDigit() || expr[i] == '.')) i++
                    tokens.add(Token.Number(expr.substring(start, i).toDouble()))
                }
                c.isLetter() -> {
                    val start = i
                    while (i < expr.length && expr[i].isLetter()) i++
                    val name = expr.substring(start, i)
                    when (name.lowercase()) {
                        "pi" -> tokens.add(Token.Number(Math.PI))
                        "e" -> tokens.add(Token.Number(Math.E))
                        else -> tokens.add(Token.Function(name.lowercase()))
                    }
                }
                c == '+' -> { tokens.add(Token.Op('+')); i++ }
                c == '-' -> { tokens.add(Token.Op('-')); i++ }
                c == '*' -> { tokens.add(Token.Op('*')); i++ }
                c == '/' -> { tokens.add(Token.Op('/')); i++ }
                c == '^' -> { tokens.add(Token.Op('^')); i++ }
                c == '%' -> { tokens.add(Token.Op('%')); i++ }
                c == '(' -> { tokens.add(Token.LParen); i++ }
                c == ')' -> { tokens.add(Token.RParen); i++ }
                c == ',' -> { i++ } // skip commas in function args
                else -> throw IllegalArgumentException("Unknown character: $c")
            }
        }
        return tokens
    }

    private sealed class Token {
        data class Number(val value: Double) : Token()
        data class Op(val op: Char) : Token()
        data class Function(val name: String) : Token()
        data object LParen : Token()
        data object RParen : Token()
    }

    private class Parser(private val tokens: List<Token>) {
        private var pos = 0

        fun hasMore(): Boolean = pos < tokens.size
        fun peek(): Token? = tokens.getOrNull(pos)

        fun parseExpression(): Double {
            var result = parseTerm()
            while (hasMore()) {
                when ((peek() as? Token.Op)?.op) {
                    '+' -> { pos++; result += parseTerm() }
                    '-' -> { pos++; result -= parseTerm() }
                    else -> break
                }
            }
            return result
        }

        private fun parseTerm(): Double {
            var result = parsePower()
            while (hasMore()) {
                when ((peek() as? Token.Op)?.op) {
                    '*' -> { pos++; result *= parsePower() }
                    '/' -> {
                        pos++
                        val divisor = parsePower()
                        if (divisor == 0.0) throw ArithmeticException("Division by zero")
                        result /= divisor
                    }
                    '%' -> {
                        pos++
                        val divisor = parsePower()
                        if (divisor == 0.0) throw ArithmeticException("Division by zero")
                        result %= divisor
                    }
                    else -> break
                }
            }
            return result
        }

        private fun parsePower(): Double {
            var result = parseUnary()
            if (hasMore() && (peek() as? Token.Op)?.op == '^') {
                pos++
                val exponent = parseUnary()
                result = result.pow(exponent)
            }
            return result
        }

        private fun parseUnary(): Double {
            if (hasMore() && (peek() as? Token.Op)?.op == '-') {
                pos++
                return -parseAtom()
            }
            if (hasMore() && (peek() as? Token.Op)?.op == '+') {
                pos++
            }
            return parseAtom()
        }

        private fun parseAtom(): Double {
            val token = peek() ?: throw IllegalArgumentException("Unexpected end of expression")

            return when (token) {
                is Token.Number -> {
                    pos++
                    token.value
                }
                is Token.Function -> {
                    pos++
                    if (peek() != Token.LParen) {
                        throw IllegalArgumentException("Expected '(' after function ${token.name}")
                    }
                    pos++ // skip (
                    val arg = parseExpression()
                    if (peek() != Token.RParen) {
                        throw IllegalArgumentException("Expected ')' after function argument")
                    }
                    pos++ // skip )
                    applyFunction(token.name, arg)
                }
                is Token.LParen -> {
                    pos++ // skip (
                    val result = parseExpression()
                    if (peek() != Token.RParen) {
                        throw IllegalArgumentException("Mismatched parentheses")
                    }
                    pos++ // skip )
                    result
                }
                else -> throw IllegalArgumentException("Unexpected token: $token")
            }
        }

        private fun applyFunction(name: String, arg: Double): Double {
            return when (name) {
                "sqrt" -> {
                    if (arg < 0) throw ArithmeticException("Square root of negative number")
                    sqrt(arg)
                }
                "sin" -> sin(arg)
                "cos" -> cos(arg)
                "tan" -> tan(arg)
                "log" -> {
                    if (arg <= 0) throw ArithmeticException("Logarithm of non-positive number")
                    log10(arg)
                }
                "ln" -> {
                    if (arg <= 0) throw ArithmeticException("Logarithm of non-positive number")
                    ln(arg)
                }
                "abs" -> abs(arg)
                "ceil" -> ceil(arg)
                "floor" -> floor(arg)
                "round" -> round(arg)
                else -> throw IllegalArgumentException("Unknown function: $name")
            }
        }
    }
}
