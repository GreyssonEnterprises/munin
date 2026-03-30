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

/// Query complexity levels for routing decisions.
enum class QueryComplexity {
    SIMPLE,    // L1: calendar CRUD, reminders, factual lookups
    STANDARD,  // L2: receipt scanning, summaries, multi-step with clear intent
    COMPLEX,   // L3: analysis, pattern finding, professional writing
    ADVANCED   // L4: research, complex reasoning, multi-domain synthesis
}

/// Thinking depth for models that support it (e.g., Gemini Flash).
enum class ThinkingLevel {
    LOW, MEDIUM, HIGH
}

/// Subscription tier for managed users.
enum class SubscriptionTier {
    BYOK,     // Free, user's own API key
    BASIC,    // $5/mo, Gemini Flash only
    PLUS,     // $10/mo, Flash + mid-tier models
    PREMIUM   // $20/mo, full model roster
}

/// The result of routing a query to a specific model.
data class RouteDecision(
    val model: String,
    val thinkingLevel: ThinkingLevel? = null,
    val maxTokens: Int,
    val reason: String,
    val complexity: QueryComplexity,
)
