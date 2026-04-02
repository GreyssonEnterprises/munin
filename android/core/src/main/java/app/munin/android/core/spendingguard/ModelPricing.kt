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

package app.munin.android.core.spendingguard

/// Per-model pricing for cost estimation. Mirrors iOS ModelPricing.
data class ModelPricing(
    val modelId: String,
    val inputPricePerMillion: Double,
    val outputPricePerMillion: Double,
) {
    /// Estimate cost for a given number of input and output tokens.
    fun estimateCost(tokensIn: Int, tokensOut: Int): Double {
        return (tokensIn * inputPricePerMillion / 1_000_000) +
            (tokensOut * outputPricePerMillion / 1_000_000)
    }

    companion object {
        val DEFAULT_PRICING = listOf(
            ModelPricing("gpt-4o", 2.50, 10.00),
            ModelPricing("gpt-4o-mini", 0.15, 0.60),
            ModelPricing("gpt-4-turbo", 10.00, 30.00),
            ModelPricing("claude-sonnet-4-20250514", 3.00, 15.00),
            ModelPricing("claude-haiku-3-5-20241022", 0.80, 4.00),
            ModelPricing("claude-opus-4-20250514", 15.00, 75.00),
            ModelPricing("gemini-3.1-pro", 1.25, 5.00),
            ModelPricing("gemini-3.1-flash", 0.15, 0.60),
            ModelPricing("gemini-2.5-pro", 1.25, 5.00),
            ModelPricing("gemini-2.5-flash", 0.15, 0.60),
        )

        fun forModel(modelId: String): ModelPricing {
            return DEFAULT_PRICING.firstOrNull { modelId.contains(it.modelId) }
                ?: ModelPricing(modelId, 1.00, 3.00) // Conservative default
        }
    }
}
