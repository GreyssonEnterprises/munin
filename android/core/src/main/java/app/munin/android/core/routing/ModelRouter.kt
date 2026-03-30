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

/// Routes queries to the appropriate model based on complexity, tier, and provider.
class ModelRouter(
    private val classifier: QueryClassifier = QueryClassifier(),
    private val config: RoutingConfig = RoutingConfig(),
) {
    /// Route a query to the best model for the user's context.
    fun route(
        query: String,
        tier: SubscriptionTier,
        providerType: ProviderType,
        conversationMessageCount: Int = 0,
        hasAttachment: Boolean = false,
        userOverrideModel: String? = null,
    ): RouteDecision {
        // 1. User override bypasses all routing
        if (userOverrideModel != null) {
            val complexity = classifier.classify(query, conversationMessageCount, hasAttachment)
            return RouteDecision(
                model = userOverrideModel,
                maxTokens = 4096,
                reason = "user-override",
                complexity = complexity,
            )
        }

        // 2. Classify query
        val complexity = classifier.classify(query, conversationMessageCount, hasAttachment)

        // 3. Route based on tier
        return if (tier == SubscriptionTier.BYOK) {
            config.getByokRoute(providerType, complexity)
        } else {
            config.getManagedRoute(tier, complexity, hasAttachment)
        }
    }

    /// Route to a specific model without classification (for fixed-model scenarios).
    fun routeFixed(model: String, complexity: QueryComplexity): RouteDecision {
        return RouteDecision(
            model = model,
            maxTokens = 4096,
            reason = "fixed",
            complexity = complexity,
        )
    }
}
