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

/// Model pool mappings and interaction limits for each subscription tier.
class RoutingConfig {

    /// Route a managed-tier user to the appropriate OpenRouter model.
    fun getManagedRoute(
        tier: SubscriptionTier,
        complexity: QueryComplexity,
        needsVision: Boolean,
    ): RouteDecision {
        return when (tier) {
            SubscriptionTier.BYOK -> throw IllegalArgumentException("BYOK tier should use getByokRoute")
            SubscriptionTier.BASIC -> getBasicRoute(complexity)
            SubscriptionTier.PLUS -> getPlusRoute(complexity)
            SubscriptionTier.PREMIUM -> getPremiumRoute(complexity, needsVision)
        }
    }

    /// Route a BYOK user based on their configured provider.
    fun getByokRoute(providerType: ProviderType, complexity: QueryComplexity): RouteDecision {
        return when (providerType) {
            ProviderType.OPENAI -> getOpenAIByokRoute(complexity)
            ProviderType.ANTHROPIC -> getAnthropicByokRoute(complexity)
            ProviderType.GOOGLE -> getGoogleByokRoute(complexity)
            else -> RouteDecision(
                model = providerType.defaultModel,
                maxTokens = 4096,
                reason = "byok-${providerType.value}-default",
                complexity = complexity,
            )
        }
    }

    /// Monthly interaction limit for a given tier.
    fun getMonthlyLimit(tier: SubscriptionTier): Int {
        return when (tier) {
            SubscriptionTier.BYOK -> Int.MAX_VALUE
            SubscriptionTier.BASIC -> BASIC_MONTHLY_LIMIT
            SubscriptionTier.PLUS -> PLUS_MONTHLY_LIMIT
            SubscriptionTier.PREMIUM -> PREMIUM_MONTHLY_LIMIT
        }
    }

    // -- BASIC tier: All levels use Flash with escalating thinking --

    private fun getBasicRoute(complexity: QueryComplexity): RouteDecision {
        val thinking = when (complexity) {
            QueryComplexity.SIMPLE -> ThinkingLevel.LOW
            QueryComplexity.STANDARD -> ThinkingLevel.MEDIUM
            QueryComplexity.COMPLEX -> ThinkingLevel.HIGH
            QueryComplexity.ADVANCED -> ThinkingLevel.HIGH
        }
        return RouteDecision(
            model = GEMINI_FLASH,
            thinkingLevel = thinking,
            maxTokens = 4096,
            reason = "basic-flash-${thinking.name.lowercase()}",
            complexity = complexity,
        )
    }

    // -- PLUS tier: Flash for L1/L2, Haiku for L3, GPT Mini for L4 --

    private fun getPlusRoute(complexity: QueryComplexity): RouteDecision {
        return when (complexity) {
            QueryComplexity.SIMPLE -> RouteDecision(
                model = GEMINI_FLASH,
                thinkingLevel = ThinkingLevel.LOW,
                maxTokens = 4096,
                reason = "plus-flash-low",
                complexity = complexity,
            )
            QueryComplexity.STANDARD -> RouteDecision(
                model = GEMINI_FLASH,
                thinkingLevel = ThinkingLevel.MEDIUM,
                maxTokens = 4096,
                reason = "plus-flash-medium",
                complexity = complexity,
            )
            QueryComplexity.COMPLEX -> RouteDecision(
                model = HAIKU,
                maxTokens = 4096,
                reason = "plus-haiku",
                complexity = complexity,
            )
            QueryComplexity.ADVANCED -> RouteDecision(
                model = GPT_MINI,
                maxTokens = 4096,
                reason = "plus-gpt-mini",
                complexity = complexity,
            )
        }
    }

    // -- PREMIUM tier: Flash L1/L2, Sonnet (or GPT if vision) L3, GPT Full L4 --

    private fun getPremiumRoute(complexity: QueryComplexity, needsVision: Boolean): RouteDecision {
        return when (complexity) {
            QueryComplexity.SIMPLE -> RouteDecision(
                model = GEMINI_FLASH,
                thinkingLevel = ThinkingLevel.LOW,
                maxTokens = 4096,
                reason = "premium-flash-low",
                complexity = complexity,
            )
            QueryComplexity.STANDARD -> RouteDecision(
                model = GEMINI_FLASH,
                thinkingLevel = ThinkingLevel.MEDIUM,
                maxTokens = 4096,
                reason = "premium-flash-medium",
                complexity = complexity,
            )
            QueryComplexity.COMPLEX -> {
                val model = if (needsVision) GPT_FULL else SONNET
                val reason = if (needsVision) "premium-gpt-vision" else "premium-sonnet"
                RouteDecision(
                    model = model,
                    maxTokens = 8192,
                    reason = reason,
                    complexity = complexity,
                )
            }
            QueryComplexity.ADVANCED -> RouteDecision(
                model = GPT_FULL,
                maxTokens = 8192,
                reason = "premium-gpt-full",
                complexity = complexity,
            )
        }
    }

    // -- BYOK provider-specific routing --

    private fun getOpenAIByokRoute(complexity: QueryComplexity): RouteDecision {
        return when (complexity) {
            QueryComplexity.SIMPLE -> RouteDecision(
                model = GPT_NANO_BYOK,
                maxTokens = 4096,
                reason = "byok-openai-nano",
                complexity = complexity,
            )
            QueryComplexity.STANDARD -> RouteDecision(
                model = GPT_MINI_BYOK,
                maxTokens = 4096,
                reason = "byok-openai-mini",
                complexity = complexity,
            )
            QueryComplexity.COMPLEX, QueryComplexity.ADVANCED -> RouteDecision(
                model = GPT_FULL_BYOK,
                maxTokens = 8192,
                reason = "byok-openai-full",
                complexity = complexity,
            )
        }
    }

    private fun getAnthropicByokRoute(complexity: QueryComplexity): RouteDecision {
        return when (complexity) {
            QueryComplexity.SIMPLE, QueryComplexity.STANDARD -> RouteDecision(
                model = HAIKU_BYOK,
                maxTokens = 4096,
                reason = "byok-anthropic-haiku",
                complexity = complexity,
            )
            QueryComplexity.COMPLEX, QueryComplexity.ADVANCED -> RouteDecision(
                model = SONNET_BYOK,
                maxTokens = 8192,
                reason = "byok-anthropic-sonnet",
                complexity = complexity,
            )
        }
    }

    private fun getGoogleByokRoute(complexity: QueryComplexity): RouteDecision {
        return when (complexity) {
            QueryComplexity.SIMPLE -> RouteDecision(
                model = GEMINI_FLASH_BYOK,
                thinkingLevel = ThinkingLevel.LOW,
                maxTokens = 4096,
                reason = "byok-google-flash-low",
                complexity = complexity,
            )
            QueryComplexity.STANDARD -> RouteDecision(
                model = GEMINI_FLASH_BYOK,
                thinkingLevel = ThinkingLevel.MEDIUM,
                maxTokens = 4096,
                reason = "byok-google-flash-medium",
                complexity = complexity,
            )
            QueryComplexity.COMPLEX -> RouteDecision(
                model = GEMINI_FLASH_BYOK,
                thinkingLevel = ThinkingLevel.HIGH,
                maxTokens = 4096,
                reason = "byok-google-flash-high",
                complexity = complexity,
            )
            QueryComplexity.ADVANCED -> RouteDecision(
                model = GEMINI_PRO_BYOK,
                maxTokens = 8192,
                reason = "byok-google-pro",
                complexity = complexity,
            )
        }
    }

    companion object {
        // Model IDs — OpenRouter format for managed tiers
        const val GEMINI_FLASH = "google/gemini-3-flash-preview"
        const val GEMINI_FLASH_BYOK = "gemini-3-flash"
        const val GEMINI_PRO_BYOK = "gemini-3.1-pro"
        const val HAIKU = "anthropic/claude-haiku-4.5"
        const val HAIKU_BYOK = "claude-haiku-4.5"
        const val SONNET = "anthropic/claude-sonnet-4.6"
        const val SONNET_BYOK = "claude-sonnet-4.6"
        const val GPT_MINI = "openai/gpt-5.4-mini"
        const val GPT_MINI_BYOK = "gpt-5.4-mini"
        const val GPT_NANO_BYOK = "gpt-5.4-nano"
        const val GPT_FULL = "openai/gpt-5.4"
        const val GPT_FULL_BYOK = "gpt-5.4"

        // Monthly interaction limits
        const val BASIC_MONTHLY_LIMIT = 1500
        const val PLUS_MONTHLY_LIMIT = 3000
        const val PREMIUM_MONTHLY_LIMIT = 10000
    }
}
