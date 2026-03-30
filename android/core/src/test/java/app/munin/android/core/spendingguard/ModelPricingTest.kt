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

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ModelPricingTest {

    @Test
    fun `forModel returns known model pricing`() {
        val pricing = ModelPricing.forModel("gpt-4o")
        assertEquals(2.50, pricing.inputPricePerMillion, 0.001)
        assertEquals(10.00, pricing.outputPricePerMillion, 0.001)
    }

    @Test
    fun `forModel returns default for unknown model`() {
        val pricing = ModelPricing.forModel("some-unknown-model-xyz")
        assertEquals(1.00, pricing.inputPricePerMillion, 0.001)
        assertEquals(3.00, pricing.outputPricePerMillion, 0.001)
    }

    @Test
    fun `estimateCost calculates correctly`() {
        val pricing = ModelPricing("test", 10.0, 30.0) // $10/M in, $30/M out
        val cost = pricing.estimateCost(tokensIn = 1_000_000, tokensOut = 1_000_000)
        assertEquals(40.0, cost, 0.001)
    }

    @Test
    fun `estimateCost with zero tokens returns zero`() {
        val pricing = ModelPricing("test", 10.0, 30.0)
        val cost = pricing.estimateCost(tokensIn = 0, tokensOut = 0)
        assertEquals(0.0, cost, 0.001)
    }

    @Test
    fun `estimateCost scales with token count`() {
        val pricing = ModelPricing("test", 10.0, 30.0)
        val cost500k = pricing.estimateCost(tokensIn = 500_000, tokensOut = 500_000)
        val cost1M = pricing.estimateCost(tokensIn = 1_000_000, tokensOut = 1_000_000)
        assertEquals(cost500k * 2, cost1M, 0.001)
    }

    @Test
    fun `DEFAULT_PRICING contains expected models`() {
        val modelIds = ModelPricing.DEFAULT_PRICING.map { it.modelId }
        assertTrue(modelIds.contains("gpt-4o"))
        assertTrue(modelIds.contains("gpt-4o-mini"))
        assertTrue(modelIds.contains("gpt-4-turbo"))
    }

    @Test
    fun `forModel matches partial model IDs`() {
        // "gpt-4o" should match a request for "gpt-4o-2024-08-06"
        val pricing = ModelPricing.forModel("gpt-4o-2024-08-06")
        assertTrue(pricing.inputPricePerMillion > 0)
    }
}
