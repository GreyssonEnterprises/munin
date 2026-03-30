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
import GRDB
@testable import PocketAgent

final class SpendingGuardTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var usageStore: UsageStore!
    private var guard_: SpendingGuard!
    private var convStore: ConversationStore!
    private var testConvId: String!

    override func setUp() async throws {
        dbQueue    = try TestHelpers.makeDatabase()
        usageStore = UsageStore(dbQueue: dbQueue)
        guard_     = SpendingGuard(usageStore: usageStore)
        convStore  = ConversationStore(dbQueue: dbQueue)

        let conv   = try await TestHelpers.makeConversation(store: convStore, title: "SpendTest")
        testConvId = conv.id

        // Clear any persisted limits from previous test runs
        UserDefaults.standard.removeObject(forKey: SpendLimit.defaultsKey)
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: SpendLimit.defaultsKey)
    }

    // MARK: - canSpend (no limits)

    func testCanSpendAllowedWhenNoLimitsSet() async {
        let decision = await guard_.canSpend()
        XCTAssertTrue(decision.isAllowed)
    }

    func testCanSpendAllowedWhenAllLimitsNil() async {
        await guard_.setLimits(SpendLimit(daily: nil, weekly: nil, monthly: nil))
        let decision = await guard_.canSpend()
        XCTAssertTrue(decision.isAllowed)
    }

    // MARK: - canSpend (daily limit)

    func testCanSpendAllowedWhenUnderDailyLimit() async throws {
        await guard_.setLimits(SpendLimit(daily: 1.00))
        await guard_.recordUsage(conversationId: testConvId, modelId: "gpt-4o", tokensIn: 100, tokensOut: 50)
        let decision = await guard_.canSpend()
        XCTAssertTrue(decision.isAllowed)
    }

    func testCanSpendBlockedWhenDailyLimitExceeded() async throws {
        await guard_.setLimits(SpendLimit(daily: 0.001))
        // Insert a record directly with today's timestamp and cost above the limit
        let record = UsageRecord(
            conversationId: testConvId,
            modelId: "gpt-4o",
            tokensIn: 0,
            tokensOut: 0,
            estimatedCost: 0.002,
            createdAt: Int64(Date().timeIntervalSince1970)
        )
        try await usageStore.insert(record)
        let decision = await guard_.canSpend()
        XCTAssertFalse(decision.isAllowed)
    }

    func testCanSpendBlockedMessageContainsDailyLimit() async throws {
        await guard_.setLimits(SpendLimit(daily: 0.50))
        let record = UsageRecord(
            conversationId: testConvId,
            modelId: "gpt-4o",
            tokensIn: 0,
            tokensOut: 0,
            estimatedCost: 1.00,
            createdAt: Int64(Date().timeIntervalSince1970)
        )
        try await usageStore.insert(record)
        let decision = await guard_.canSpend()
        if case .blocked(let reason) = decision {
            XCTAssertTrue(reason.contains("Daily"), "Expected 'Daily' in: \(reason)")
            XCTAssertTrue(reason.contains("$0.50"), "Expected '$0.50' in: \(reason)")
        } else {
            XCTFail("Expected .blocked, got .allowed")
        }
    }

    // MARK: - canSpend (weekly limit)

    func testCanSpendBlockedWhenWeeklyLimitExceeded() async throws {
        await guard_.setLimits(SpendLimit(weekly: 0.001))
        let record = UsageRecord(
            conversationId: testConvId,
            modelId: "gpt-4o",
            tokensIn: 0,
            tokensOut: 0,
            estimatedCost: 0.005,
            createdAt: Int64(Date().timeIntervalSince1970)
        )
        try await usageStore.insert(record)
        let decision = await guard_.canSpend()
        XCTAssertFalse(decision.isAllowed)
    }

    func testCanSpendBlockedMessageContainsWeekly() async throws {
        await guard_.setLimits(SpendLimit(weekly: 2.00))
        let record = UsageRecord(
            conversationId: testConvId,
            modelId: "gpt-4o",
            tokensIn: 0,
            tokensOut: 0,
            estimatedCost: 3.00,
            createdAt: Int64(Date().timeIntervalSince1970)
        )
        try await usageStore.insert(record)
        let decision = await guard_.canSpend()
        if case .blocked(let reason) = decision {
            XCTAssertTrue(reason.contains("Weekly"), "Expected 'Weekly' in: \(reason)")
        } else {
            XCTFail("Expected .blocked")
        }
    }

    // MARK: - canSpend (monthly limit)

    func testCanSpendBlockedWhenMonthlyLimitExceeded() async throws {
        await guard_.setLimits(SpendLimit(monthly: 0.001))
        let record = UsageRecord(
            conversationId: testConvId,
            modelId: "gpt-4o",
            tokensIn: 0,
            tokensOut: 0,
            estimatedCost: 5.00,
            createdAt: Int64(Date().timeIntervalSince1970)
        )
        try await usageStore.insert(record)
        let decision = await guard_.canSpend()
        XCTAssertFalse(decision.isAllowed)
    }

    func testCanSpendBlockedMessageContainsMonthly() async throws {
        await guard_.setLimits(SpendLimit(monthly: 5.00))
        let record = UsageRecord(
            conversationId: testConvId,
            modelId: "gpt-4o",
            tokensIn: 0,
            tokensOut: 0,
            estimatedCost: 10.00,
            createdAt: Int64(Date().timeIntervalSince1970)
        )
        try await usageStore.insert(record)
        let decision = await guard_.canSpend()
        if case .blocked(let reason) = decision {
            XCTAssertTrue(reason.contains("Monthly"), "Expected 'Monthly' in: \(reason)")
        } else {
            XCTFail("Expected .blocked")
        }
    }

    // MARK: - recordUsage

    func testRecordUsageCreatesRecord() async throws {
        await guard_.recordUsage(
            conversationId: testConvId,
            modelId: "gpt-4o",
            tokensIn: 1000,
            tokensOut: 500
        )
        let records = try await usageStore.fetchByConversation(testConvId)
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records[0].tokensIn,  1000)
        XCTAssertEqual(records[0].tokensOut, 500)
        XCTAssertEqual(records[0].modelId,   "gpt-4o")
    }

    func testRecordUsageEstimatesCostCorrectly() async throws {
        await guard_.recordUsage(
            conversationId: testConvId,
            modelId: "gpt-4o",
            tokensIn: 1000,
            tokensOut: 1000
        )
        let records = try await usageStore.fetchByConversation(testConvId)
        let expectedCost = ModelPricing.estimateCost(modelId: "gpt-4o", tokensIn: 1000, tokensOut: 1000)
        XCTAssertEqual(records[0].estimatedCost, expectedCost, accuracy: 0.000001)
    }

    func testRecordUsageMultipleTurns() async throws {
        for _ in 0..<3 {
            await guard_.recordUsage(
                conversationId: testConvId,
                modelId: "gpt-4o-mini",
                tokensIn: 100,
                tokensOut: 50
            )
        }
        let records = try await usageStore.fetchByConversation(testConvId)
        XCTAssertEqual(records.count, 3)
    }

    // MARK: - dailySpend

    func testDailySpendZeroWhenEmpty() async {
        let spend = await guard_.dailySpend()
        XCTAssertEqual(spend, 0.0, accuracy: 0.000001)
    }

    func testDailySpendReflectsRecordedUsage() async throws {
        await guard_.recordUsage(
            conversationId: testConvId,
            modelId: "gpt-4o",
            tokensIn: 1000,
            tokensOut: 1000
        )
        let spend = await guard_.dailySpend()
        let expected = ModelPricing.estimateCost(modelId: "gpt-4o", tokensIn: 1000, tokensOut: 1000)
        XCTAssertEqual(spend, expected, accuracy: 0.000001)
    }

    // MARK: - weeklySpend

    func testWeeklySpendZeroWhenEmpty() async {
        let spend = await guard_.weeklySpend()
        XCTAssertEqual(spend, 0.0, accuracy: 0.000001)
    }

    func testWeeklySpendAccumulatesMultipleRecords() async {
        await guard_.recordUsage(conversationId: testConvId, modelId: "gpt-4o-mini", tokensIn: 100, tokensOut: 50)
        await guard_.recordUsage(conversationId: testConvId, modelId: "gpt-4o-mini", tokensIn: 100, tokensOut: 50)
        let spend = await guard_.weeklySpend()
        let single = ModelPricing.estimateCost(modelId: "gpt-4o-mini", tokensIn: 100, tokensOut: 50)
        XCTAssertEqual(spend, single * 2, accuracy: 0.000001)
    }

    // MARK: - monthlySpend

    func testMonthlySpendZeroWhenEmpty() async {
        let spend = await guard_.monthlySpend()
        XCTAssertEqual(spend, 0.0, accuracy: 0.000001)
    }

    func testMonthlySpendGreaterThanOrEqualDailySpend() async {
        await guard_.recordUsage(conversationId: testConvId, modelId: "gpt-4o", tokensIn: 500, tokensOut: 200)
        let daily   = await guard_.dailySpend()
        let monthly = await guard_.monthlySpend()
        XCTAssertGreaterThanOrEqual(monthly, daily)
    }

    // MARK: - conversationSpend

    func testConversationSpendZeroWhenEmpty() async {
        let spend = await guard_.conversationSpend(conversationId: testConvId)
        XCTAssertEqual(spend, 0.0, accuracy: 0.000001)
    }

    func testConversationSpendAccumulatesCorrectly() async {
        await guard_.recordUsage(conversationId: testConvId, modelId: "gpt-4o", tokensIn: 1000, tokensOut: 500)
        await guard_.recordUsage(conversationId: testConvId, modelId: "gpt-4o", tokensIn: 1000, tokensOut: 500)
        let spend = await guard_.conversationSpend(conversationId: testConvId)
        let single = ModelPricing.estimateCost(modelId: "gpt-4o", tokensIn: 1000, tokensOut: 500)
        XCTAssertEqual(spend, single * 2, accuracy: 0.000001)
    }

    func testConversationSpendIsolatedToConversation() async throws {
        let conv2 = try await TestHelpers.makeConversation(store: convStore, title: "Other")
        await guard_.recordUsage(conversationId: testConvId, modelId: "gpt-4o", tokensIn: 1000, tokensOut: 500)
        await guard_.recordUsage(conversationId: conv2.id,  modelId: "gpt-4o", tokensIn: 999,  tokensOut: 999)

        let spend1 = await guard_.conversationSpend(conversationId: testConvId)
        let expected = ModelPricing.estimateCost(modelId: "gpt-4o", tokensIn: 1000, tokensOut: 500)
        XCTAssertEqual(spend1, expected, accuracy: 0.000001)
    }

    // MARK: - setLimits / currentLimits

    func testSetLimitsPersistsAndReturns() async {
        let limits = SpendLimit(daily: 1.0, weekly: 5.0, monthly: 20.0)
        await guard_.setLimits(limits)
        let current = await guard_.currentLimits
        XCTAssertEqual(current.daily,   1.0)
        XCTAssertEqual(current.weekly,  5.0)
        XCTAssertEqual(current.monthly, 20.0)
    }

    func testSetLimitsAllowsNilToRemoveLimit() async {
        await guard_.setLimits(SpendLimit(daily: 1.0))
        await guard_.setLimits(SpendLimit(daily: nil))
        let current = await guard_.currentLimits
        XCTAssertNil(current.daily)
    }

    // MARK: - SpendDecision helpers

    func testSpendDecisionAllowedIsAllowed() {
        XCTAssertTrue(SpendDecision.allowed.isAllowed)
    }

    func testSpendDecisionBlockedIsNotAllowed() {
        XCTAssertFalse(SpendDecision.blocked(reason: "test").isAllowed)
    }
}
