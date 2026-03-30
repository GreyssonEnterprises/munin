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

class SpendingDecisionTest {

    @Test
    fun `Allowed contains remaining budgets`() {
        val decision = SpendingDecision.Allowed(
            dailyRemaining = 4.50,
            conversationRemaining = 0.80,
        )
        assertEquals(4.50, decision.dailyRemaining, 0.001)
        assertEquals(0.80, decision.conversationRemaining, 0.001)
    }

    @Test
    fun `DailyLimitReached contains spend and limit`() {
        val decision = SpendingDecision.DailyLimitReached(
            currentSpend = 5.00,
            limit = 5.00,
        )
        assertEquals(5.00, decision.currentSpend, 0.001)
        assertEquals(5.00, decision.limit, 0.001)
    }

    @Test
    fun `ConversationLimitReached contains spend and limit`() {
        val decision = SpendingDecision.ConversationLimitReached(
            currentSpend = 1.00,
            limit = 1.00,
        )
        assertEquals(1.00, decision.currentSpend, 0.001)
    }

    @Test
    fun `exhaustive when covers all cases`() {
        val decisions = listOf(
            SpendingDecision.Allowed(4.0, 0.5),
            SpendingDecision.DailyLimitReached(5.0, 5.0),
            SpendingDecision.ConversationLimitReached(1.0, 1.0),
        )

        for (decision in decisions) {
            val result = when (decision) {
                is SpendingDecision.Allowed -> "allowed"
                is SpendingDecision.DailyLimitReached -> "daily"
                is SpendingDecision.ConversationLimitReached -> "conversation"
            }
            assertTrue(result.isNotEmpty())
        }
    }
}
