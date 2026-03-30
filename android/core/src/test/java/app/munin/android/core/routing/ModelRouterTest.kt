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

package app.munin.android.core.routing

import app.munin.android.core.llm.ProviderType
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

class ModelRouterTest {

    private lateinit var router: ModelRouter

    @Before
    fun setUp() {
        router = ModelRouter()
    }

    // --- BYOK OpenAI routing ---

    @Test
    fun `byok openai simple routes to nano`() {
        val result = router.route(
            query = "What time is it?",
            tier = SubscriptionTier.BYOK,
            providerType = ProviderType.OPENAI,
        )
        assertEquals(RoutingConfig.GPT_NANO_BYOK, result.model)
    }

    @Test
    fun `byok openai standard routes to mini`() {
        val result = router.route(
            query = "Summarize my day and list upcoming events",
            tier = SubscriptionTier.BYOK,
            providerType = ProviderType.OPENAI,
        )
        assertEquals(RoutingConfig.GPT_MINI_BYOK, result.model)
    }

    @Test
    fun `byok openai complex routes to gpt full`() {
        val result = router.route(
            query = "Analyze my spending this month and compare it to last month to find patterns",
            tier = SubscriptionTier.BYOK,
            providerType = ProviderType.OPENAI,
        )
        assertEquals(RoutingConfig.GPT_FULL_BYOK, result.model)
    }

    // --- BYOK Anthropic routing ---

    @Test
    fun `byok anthropic simple routes to haiku`() {
        val result = router.route(
            query = "Set a timer for 5 minutes",
            tier = SubscriptionTier.BYOK,
            providerType = ProviderType.ANTHROPIC,
        )
        assertEquals(RoutingConfig.HAIKU_BYOK, result.model)
    }

    @Test
    fun `byok anthropic complex routes to sonnet`() {
        val result = router.route(
            query = "Analyze my spending this month and compare patterns across categories",
            tier = SubscriptionTier.BYOK,
            providerType = ProviderType.ANTHROPIC,
        )
        assertEquals(RoutingConfig.SONNET_BYOK, result.model)
    }

    // --- BYOK Google routing ---

    @Test
    fun `byok google simple routes to flash low`() {
        val result = router.route(
            query = "What's the weather?",
            tier = SubscriptionTier.BYOK,
            providerType = ProviderType.GOOGLE,
        )
        assertEquals(RoutingConfig.GEMINI_FLASH_BYOK, result.model)
        assertEquals(ThinkingLevel.LOW, result.thinkingLevel)
    }

    @Test
    fun `byok google standard routes to flash medium`() {
        val result = router.route(
            query = "Summarize my day and check for conflicts",
            tier = SubscriptionTier.BYOK,
            providerType = ProviderType.GOOGLE,
        )
        assertEquals(RoutingConfig.GEMINI_FLASH_BYOK, result.model)
        assertEquals(ThinkingLevel.MEDIUM, result.thinkingLevel)
    }

    @Test
    fun `byok google advanced routes to pro`() {
        val result = router.route(
            query = "Research the best insurance plans and evaluate the tradeoffs comprehensively",
            tier = SubscriptionTier.BYOK,
            providerType = ProviderType.GOOGLE,
        )
        assertEquals(RoutingConfig.GEMINI_PRO_BYOK, result.model)
    }

    // --- Managed tier routing ---

    @Test
    fun `managed basic always routes to flash`() {
        val simple = router.route("hi", SubscriptionTier.BASIC, ProviderType.OPENAI)
        val complex = router.route(
            "Analyze and compare spending patterns across multiple categories",
            SubscriptionTier.BASIC,
            ProviderType.OPENAI,
        )
        assertEquals(RoutingConfig.GEMINI_FLASH, simple.model)
        assertEquals(RoutingConfig.GEMINI_FLASH, complex.model)
    }

    @Test
    fun `managed plus complex routes to haiku or mini`() {
        val result = router.route(
            query = "Analyze my spending this month and compare patterns",
            tier = SubscriptionTier.PLUS,
            providerType = ProviderType.OPENAI,
        )
        val validModels = listOf(RoutingConfig.HAIKU, RoutingConfig.GPT_MINI)
        assertTrue(
            "Plus complex should route to Haiku or GPT Mini, got: ${result.model}",
            result.model in validModels
        )
    }

    @Test
    fun `managed premium advanced routes to premium model`() {
        val result = router.route(
            query = "Research the best insurance plans and evaluate tradeoffs comprehensively",
            tier = SubscriptionTier.PREMIUM,
            providerType = ProviderType.OPENAI,
        )
        val premiumModels = listOf(RoutingConfig.GPT_FULL, RoutingConfig.SONNET)
        assertTrue(
            "Premium advanced should route to GPT Full or Sonnet, got: ${result.model}",
            result.model in premiumModels
        )
    }

    // --- User override ---

    @Test
    fun `user override bypasses routing`() {
        val result = router.route(
            query = "hi",
            tier = SubscriptionTier.BYOK,
            providerType = ProviderType.OPENAI,
            userOverrideModel = "gpt-5.4",
        )
        assertEquals("gpt-5.4", result.model)
        assertEquals("user-override", result.reason)
    }

    // --- Custom provider ---

    @Test
    fun `custom provider uses default model`() {
        val result = router.route(
            query = "Analyze my spending",
            tier = SubscriptionTier.BYOK,
            providerType = ProviderType.CUSTOM,
        )
        assertEquals(ProviderType.CUSTOM.defaultModel, result.model)
    }

    // --- Helpers ---

    private fun assertTrue(message: String, condition: Boolean) {
        org.junit.Assert.assertTrue(message, condition)
    }
}
