// Copyright 2026 Munin Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import XCTest
@testable import PocketAgent

/// Tests for ``ContextBudget`` token allocation.
final class ContextBudgetTests: XCTestCase {

    // MARK: - Default Preset

    func testDefaultPresetValues() {
        let budget = ContextBudget.default
        XCTAssertEqual(budget.maxContextTokens, 100_000)
        XCTAssertEqual(budget.responseReserve, 4_096)
        XCTAssertEqual(budget.memoryBudget, 2_000)
        XCTAssertEqual(budget.summaryBudget, 2_000)
        XCTAssertEqual(budget.minHistoryBudget, 4_000)
        XCTAssertEqual(budget.protectedTurnCount, 3)
        XCTAssertEqual(budget.graphContextBudget, 500)
        XCTAssertEqual(budget.vaultBudget, 500)
    }

    func testDefaultHistoryBudget() {
        let budget = ContextBudget.default
        // historyBudget = max(minHistoryBudget, maxContext - response - memory - summary - graph - vault)
        let expected = 100_000 - 4_096 - 2_000 - 2_000 - 500 - 500
        XCTAssertEqual(budget.historyBudget, expected)
    }

    // MARK: - Compact Preset

    func testCompactPresetValues() {
        let budget = ContextBudget.compact
        XCTAssertEqual(budget.maxContextTokens, 8_000)
        XCTAssertEqual(budget.responseReserve, 1_024)
        XCTAssertEqual(budget.memoryBudget, 500)
        XCTAssertEqual(budget.summaryBudget, 500)
        XCTAssertEqual(budget.minHistoryBudget, 1_000)
        XCTAssertEqual(budget.protectedTurnCount, 2)
        XCTAssertEqual(budget.graphContextBudget, 200)
        XCTAssertEqual(budget.vaultBudget, 300)
    }

    func testCompactHistoryBudget() {
        let budget = ContextBudget.compact
        let computed = 8_000 - 1_024 - 500 - 500 - 200 - 300
        // Should be max(minHistoryBudget, computed)
        let expected = max(budget.minHistoryBudget, computed)
        XCTAssertEqual(budget.historyBudget, expected)
    }

    // MARK: - Custom Budget

    func testCustomBudgetHistoryNeverBelowMinimum() {
        let budget = ContextBudget(
            maxContextTokens: 1_000,
            responseReserve: 500,
            memoryBudget: 200,
            summaryBudget: 200,
            minHistoryBudget: 400,
            protectedTurnCount: 1,
            graphContextBudget: 100,
            vaultBudget: 100
        )
        // computed = 1000 - 500 - 200 - 200 - 100 - 100 = -100 (negative)
        // Should clamp to minHistoryBudget
        XCTAssertEqual(budget.historyBudget, 400)
    }

    func testHistoryBudgetExceedsMinWhenSpaceAvailable() {
        let budget = ContextBudget(
            maxContextTokens: 50_000,
            responseReserve: 2_000,
            memoryBudget: 1_000,
            summaryBudget: 1_000,
            minHistoryBudget: 2_000,
            protectedTurnCount: 2,
            graphContextBudget: 500,
            vaultBudget: 500
        )
        let expected = 50_000 - 2_000 - 1_000 - 1_000 - 500 - 500
        XCTAssertEqual(budget.historyBudget, expected)
        XCTAssertGreaterThan(budget.historyBudget, budget.minHistoryBudget)
    }

    // MARK: - Sendable Conformance

    func testContextBudgetIsSendable() {
        let budget = ContextBudget.default
        Task {
            // Compile-time check: ContextBudget must be Sendable to cross isolation boundaries.
            let _ = budget.historyBudget
        }
    }
}
