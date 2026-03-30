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

package app.munin.android.core.agent.memory

import org.junit.Assert.assertEquals
import org.junit.Test

class ContextBudgetTest {

    @Test
    fun `default budget values are correct`() {
        val budget = ContextBudget()
        assertEquals(8192, budget.totalBudget)
        assertEquals(500, budget.systemPromptBudget)
        assertEquals(1000, budget.memoryBudget)
        assertEquals(4500, budget.historyBudget)
        assertEquals(2192, budget.responseBudget)
    }

    @Test
    fun `custom budget is accepted when within total`() {
        val budget = ContextBudget(
            totalBudget = 4096,
            systemPromptBudget = 200,
            memoryBudget = 500,
            historyBudget = 2000,
            responseBudget = 1396,
        )
        assertEquals(4096, budget.totalBudget)
    }

    @Test(expected = IllegalArgumentException::class)
    fun `budget exceeding total throws exception`() {
        ContextBudget(
            totalBudget = 100,
            systemPromptBudget = 50,
            memoryBudget = 50,
            historyBudget = 50,
            responseBudget = 50,
        )
    }
}
