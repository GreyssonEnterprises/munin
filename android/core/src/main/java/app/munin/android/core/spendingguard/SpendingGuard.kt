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

import app.munin.android.core.storage.dao.UsageDao
import app.munin.android.core.storage.entity.UsageRecordEntity
import java.util.UUID

/// Tracks and enforces spending limits. Mirrors iOS SpendingGuard.
class SpendingGuard(
    private val usageDao: UsageDao,
    private val dailyLimit: Double = 5.00,
    private val perConversationLimit: Double = 1.00,
) {
    /// Check if a request is within spending limits.
    suspend fun canProceed(conversationId: String): SpendingDecision {
        val startOfDay = startOfDayMillis()
        val dailyTotal = usageDao.totalCostSince(startOfDay) ?: 0.0
        if (dailyTotal >= dailyLimit) {
            return SpendingDecision.DailyLimitReached(dailyTotal, dailyLimit)
        }

        val conversationTotal = usageDao.totalCostForConversation(conversationId) ?: 0.0
        if (conversationTotal >= perConversationLimit) {
            return SpendingDecision.ConversationLimitReached(conversationTotal, perConversationLimit)
        }

        return SpendingDecision.Allowed(
            dailyRemaining = dailyLimit - dailyTotal,
            conversationRemaining = perConversationLimit - conversationTotal,
        )
    }

    /// Record token usage after a successful request.
    suspend fun recordUsage(
        conversationId: String,
        modelId: String,
        tokensIn: Int,
        tokensOut: Int,
    ) {
        val pricing = ModelPricing.forModel(modelId)
        val cost = pricing.estimateCost(tokensIn, tokensOut)

        usageDao.insert(
            UsageRecordEntity(
                id = UUID.randomUUID().toString(),
                conversationId = conversationId,
                modelId = modelId,
                tokensIn = tokensIn,
                tokensOut = tokensOut,
                estimatedCost = cost,
                createdAt = System.currentTimeMillis(),
            )
        )
    }

    private fun startOfDayMillis(): Long {
        val now = System.currentTimeMillis()
        return now - (now % (24 * 60 * 60 * 1000))
    }
}

/// Result of a spending limit check.
sealed class SpendingDecision {
    data class Allowed(
        val dailyRemaining: Double,
        val conversationRemaining: Double,
    ) : SpendingDecision()

    data class DailyLimitReached(
        val currentSpend: Double,
        val limit: Double,
    ) : SpendingDecision()

    data class ConversationLimitReached(
        val currentSpend: Double,
        val limit: Double,
    ) : SpendingDecision()
}
