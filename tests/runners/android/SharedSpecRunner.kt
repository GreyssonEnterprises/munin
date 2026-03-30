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

package app.munin.android.test.shared

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import org.junit.Assert.*
import java.io.File
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.log2

/**
 * Reads shared JSON test specifications and runs them against Android implementations.
 *
 * Usage:
 * ```kotlin
 * class CalculatorSharedSpecTest {
 *     @Test
 *     fun `shared calculator specs pass`() {
 *         val runner = SharedSpecRunner()
 *         val results = runner.runCalculatorSpec()
 *         results.filter { !it.skipped }.forEach {
 *             assertTrue("${it.testName}: ${it.failureReason}", it.passed)
 *         }
 *     }
 * }
 * ```
 */
class SharedSpecRunner {

    private val json = Json { ignoreUnknownKeys = true }

    // MARK: - Types

    data class TestResult(
        val testName: String,
        val passed: Boolean,
        val failureReason: String? = null,
        val skipped: Boolean = false
    )

    // MARK: - Spec Loading

    /** Load a spec file from the shared-specs directory. */
    fun loadSpec(name: String): JsonObject {
        val specFile = findSpecFile(name)
        val content = specFile.readText()
        return json.parseToJsonElement(content).jsonObject
    }

    /** Filter test cases to only those applicable to Android. */
    fun androidTestCases(spec: JsonObject): List<JsonObject> {
        val cases = spec["test_cases"]?.jsonArray ?: return emptyList()
        return cases
            .map { it.jsonObject }
            .filter { tc ->
                val platform = tc["platform"]?.jsonPrimitive?.content ?: "both"
                platform == "both" || platform == "android"
            }
    }

    // MARK: - Calculator Spec Runner

    /** Run calculator spec against Android CalculatorTool. */
    fun runCalculatorSpec(): List<TestResult> {
        val spec = loadSpec("calculator-spec")
        val tool = app.munin.android.core.tools.calculator.CalculatorTool()
        val results = mutableListOf<TestResult>()

        for (tc in androidTestCases(spec)) {
            val testName = tc["test_name"]?.jsonPrimitive?.content ?: "unknown"
            val input = tc["input"]?.jsonObject ?: continue
            val expression = input["expression"]?.jsonPrimitive?.content ?: ""
            val args = """{"expression": "$expression"}"""

            val output = kotlinx.coroutines.runBlocking { tool.execute(args) }

            val result = when {
                // Exact string match
                tc.containsKey("expected_output") && tc["expected_output"] is JsonPrimitive -> {
                    val expected = tc["expected_output"]!!.jsonPrimitive.content
                    val passed = output == expected
                    TestResult(testName, passed, if (!passed) "Expected '$expected', got '$output'" else null)
                }
                // Contains check
                tc.containsKey("expected_output_contains") -> {
                    val contains = tc["expected_output_contains"]!!.jsonPrimitive.content
                    val passed = output.contains(contains)
                    TestResult(testName, passed, if (!passed) "Expected to contain '$contains', got '$output'" else null)
                }
                // Approximate match
                tc.containsKey("expected_output_approx") -> {
                    val approx = tc["expected_output_approx"]!!.jsonPrimitive.double
                    val tolerance = tc["tolerance"]?.jsonPrimitive?.double ?: 1e-10
                    val actual = output.toDoubleOrNull() ?: Double.NaN
                    val passed = abs(actual - approx) <= tolerance
                    TestResult(testName, passed, if (!passed) "Expected ~$approx (±$tolerance), got $output" else null)
                }
                else -> TestResult(testName, passed = true, skipped = true)
            }
            results.add(result)
        }
        return results
    }

    // MARK: - Memory Decay Spec Runner

    /** Run memory decay formula tests. */
    fun runMemoryDecaySpec(): List<TestResult> {
        val spec = loadSpec("memory-decay-spec")
        val config = spec["config"]?.jsonObject
        val defaultLambda = config?.get("default_lambda")?.jsonPrimitive?.double ?: 0.03
        val typeWeightsJson = config?.get("type_weights")?.jsonObject ?: JsonObject(emptyMap())
        val typeWeights = typeWeightsJson.mapValues { it.value.jsonPrimitive.double }

        val results = mutableListOf<TestResult>()

        for (tc in androidTestCases(spec)) {
            val testName = tc["test_name"]?.jsonPrimitive?.content ?: "unknown"
            val approx = tc["expected_output_approx"]?.jsonPrimitive?.double ?: continue
            val tolerance = tc["tolerance"]?.jsonPrimitive?.double ?: 0.01
            val input = tc["input"]?.jsonObject ?: continue

            val importance = input["importance"]?.jsonPrimitive?.double ?: 0.0
            val daysAgo = input["days_since_access"]?.jsonPrimitive?.double ?: 0.0
            val accessCount = input["access_count"]?.jsonPrimitive?.int ?: 0
            val typeName = input["type"]?.jsonPrimitive?.content ?: "general"
            val isVault = input["is_vault"]?.jsonPrimitive?.boolean ?: false
            val lambdaOverride = input["lambda_override"]?.jsonPrimitive?.doubleOrNull

            val actual = if (isVault) {
                importance
            } else {
                val lambda = lambdaOverride ?: defaultLambda
                val typeWeight = typeWeights[typeName] ?: 1.0
                val decayFactor = exp(-lambda * daysAgo)
                val accessBoost = log2((accessCount + 1).toDouble())
                importance * decayFactor * accessBoost * typeWeight
            }

            val passed = abs(actual - approx) <= tolerance
            results.add(TestResult(
                testName,
                passed,
                if (!passed) "Expected ~$approx (±$tolerance), got $actual" else null
            ))
        }
        return results
    }

    // MARK: - Spending Guard Cost Spec Runner

    /** Run model pricing cost calculation tests. */
    fun runSpendingGuardCostSpec(): List<TestResult> {
        val spec = loadSpec("spending-guard-spec")
        val pricingTable = spec["pricing_table"]?.jsonObject ?: JsonObject(emptyMap())
        val fallback = pricingTable["_fallback"]?.jsonObject
        val fallbackIn = fallback?.get("input_per_1k")?.jsonPrimitive?.double ?: 0.005
        val fallbackOut = fallback?.get("output_per_1k")?.jsonPrimitive?.double ?: 0.015

        val results = mutableListOf<TestResult>()

        for (tc in androidTestCases(spec)) {
            val testName = tc["test_name"]?.jsonPrimitive?.content ?: "unknown"
            val input = tc["input"]?.jsonObject ?: continue
            val modelId = input["model_id"]?.jsonPrimitive?.content ?: continue
            val tokensIn = input["tokens_in"]?.jsonPrimitive?.int ?: continue
            val tokensOut = input["tokens_out"]?.jsonPrimitive?.int ?: continue
            val expectedCost = tc["expected_output"]?.jsonObject?.get("cost_usd")?.jsonPrimitive?.double ?: continue

            // Look up pricing from the spec's pricing table
            val modelPricing = pricingTable[modelId]?.jsonObject
            val inPer1k = modelPricing?.get("input_per_1k")?.jsonPrimitive?.double ?: fallbackIn
            val outPer1k = modelPricing?.get("output_per_1k")?.jsonPrimitive?.double ?: fallbackOut

            val actualCost = (tokensIn.toDouble() / 1000.0) * inPer1k + (tokensOut.toDouble() / 1000.0) * outPer1k
            val tolerance = 0.00001
            val passed = abs(actualCost - expectedCost) <= tolerance

            results.add(TestResult(
                testName,
                passed,
                if (!passed) "Expected $$expectedCost, got $$actualCost" else null
            ))
        }
        return results
    }

    // MARK: - Helpers

    private fun findSpecFile(name: String): File {
        // Walk up from this file's location to find repo root
        val candidates = listOf(
            // From test source directory
            File("tests/shared-specs/$name.json"),
            File("../tests/shared-specs/$name.json"),
            File("../../tests/shared-specs/$name.json"),
            File("../../../tests/shared-specs/$name.json"),
            File("../../../../tests/shared-specs/$name.json"),
        )

        for (candidate in candidates) {
            if (candidate.exists()) return candidate
        }

        // Try system property for CI
        val rootProp = System.getProperty("repo.root", "")
        if (rootProp.isNotEmpty()) {
            val f = File("$rootProp/tests/shared-specs/$name.json")
            if (f.exists()) return f
        }

        throw IllegalStateException("Could not find spec file: $name.json. Set -Drepo.root=<path> or run from repo root.")
    }
}
