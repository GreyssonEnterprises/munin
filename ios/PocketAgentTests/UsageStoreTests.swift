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

final class UsageStoreTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var store: UsageStore!
    private var convStore: ConversationStore!
    private var testConvId: String!

    override func setUp() async throws {
        dbQueue   = try TestHelpers.makeDatabase()
        store     = UsageStore(dbQueue: dbQueue)
        convStore = ConversationStore(dbQueue: dbQueue)

        // All usage_records FK → conversations, so we need a real conversation.
        let conv = try await TestHelpers.makeConversation(store: convStore, title: "UsageTest")
        testConvId = conv.id
    }

    // MARK: - Helpers

    private func record(
        convId: String? = nil,
        modelId: String = "gpt-4o",
        tokensIn: Int = 100,
        tokensOut: Int = 50,
        cost: Double = 0.001,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> UsageRecord {
        UsageRecord(
            conversationId: convId ?? testConvId,
            modelId: modelId,
            tokensIn: tokensIn,
            tokensOut: tokensOut,
            estimatedCost: cost,
            createdAt: createdAt
        )
    }

    // MARK: - Insert

    func testInsertSucceeds() async throws {
        let r = record()
        try await store.insert(r)

        let all = try await store.fetchAll()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0].id, r.id)
    }

    func testInsertPreservesFields() async throws {
        let r = record(modelId: "claude-sonnet-4-20250514", tokensIn: 200, tokensOut: 80, cost: 0.0034)
        try await store.insert(r)

        let all = try await store.fetchAll()
        let saved = try XCTUnwrap(all.first)
        XCTAssertEqual(saved.modelId,       "claude-sonnet-4-20250514")
        XCTAssertEqual(saved.tokensIn,      200)
        XCTAssertEqual(saved.tokensOut,     80)
        XCTAssertEqual(saved.estimatedCost, 0.0034, accuracy: 0.000001)
    }

    func testInsertMultipleRecords() async throws {
        for i in 0..<5 {
            try await store.insert(record(cost: Double(i) * 0.001))
        }
        let all = try await store.fetchAll()
        XCTAssertEqual(all.count, 5)
    }

    // MARK: - fetchByConversation

    func testFetchByConversationReturnsOnlyMatchingConv() async throws {
        let conv2 = try await TestHelpers.makeConversation(store: convStore, title: "Other")

        try await store.insert(record(convId: testConvId))
        try await store.insert(record(convId: conv2.id))

        let results = try await store.fetchByConversation(testConvId)
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].conversationId, testConvId)
    }

    func testFetchByConversationEmptyWhenNone() async throws {
        let results = try await store.fetchByConversation(testConvId)
        XCTAssertTrue(results.isEmpty)
    }

    func testFetchByConversationSortedAscending() async throws {
        let now = Int64(Date().timeIntervalSince1970)
        try await store.insert(record(cost: 0.002, createdAt: now + 2))
        try await store.insert(record(cost: 0.001, createdAt: now + 1))
        try await store.insert(record(cost: 0.003, createdAt: now + 3))

        let results = try await store.fetchByConversation(testConvId)
        let costs = results.map { $0.estimatedCost }
        XCTAssertEqual(costs.count, 3)
        XCTAssertEqual(costs[0], 0.001, accuracy: 0.000001)
        XCTAssertEqual(costs[1], 0.002, accuracy: 0.000001)
        XCTAssertEqual(costs[2], 0.003, accuracy: 0.000001)
    }

    // MARK: - fetchByDateRange

    func testFetchByDateRangeIncludesBoundary() async throws {
        let base: Int64 = 1_700_000_000
        let from = Date(timeIntervalSince1970: TimeInterval(base))
        let to   = Date(timeIntervalSince1970: TimeInterval(base + 1000))

        try await store.insert(record(cost: 0.01, createdAt: base))          // on lower bound
        try await store.insert(record(cost: 0.02, createdAt: base + 500))    // in range
        try await store.insert(record(cost: 0.03, createdAt: base + 1000))   // on upper bound
        try await store.insert(record(cost: 0.04, createdAt: base - 1))      // before range
        try await store.insert(record(cost: 0.05, createdAt: base + 1001))   // after range

        let results = try await store.fetchByDateRange(from: from, to: to)
        XCTAssertEqual(results.count, 3)
    }

    func testFetchByDateRangeExcludesOutsideRange() async throws {
        let base: Int64 = 1_700_000_000
        let from = Date(timeIntervalSince1970: TimeInterval(base + 100))
        let to   = Date(timeIntervalSince1970: TimeInterval(base + 900))

        try await store.insert(record(createdAt: base))          // before
        try await store.insert(record(createdAt: base + 1000))   // after

        let results = try await store.fetchByDateRange(from: from, to: to)
        XCTAssertTrue(results.isEmpty)
    }

    // MARK: - fetchSince

    func testFetchSinceReturnsRecordsAtOrAfterDate() async throws {
        let base: Int64 = 1_700_000_000
        let since = Date(timeIntervalSince1970: TimeInterval(base))

        try await store.insert(record(cost: 0.01, createdAt: base - 1))  // before
        try await store.insert(record(cost: 0.02, createdAt: base))      // on boundary
        try await store.insert(record(cost: 0.03, createdAt: base + 1))  // after

        let results = try await store.fetchSince(since)
        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results[0].estimatedCost, 0.02, accuracy: 0.000001)
        XCTAssertEqual(results[1].estimatedCost, 0.03, accuracy: 0.000001)
    }

    func testFetchSinceEmptyWhenAllBefore() async throws {
        let base: Int64 = 1_700_000_000
        try await store.insert(record(createdAt: base - 100))

        let results = try await store.fetchSince(Date(timeIntervalSince1970: TimeInterval(base)))
        XCTAssertTrue(results.isEmpty)
    }

    // MARK: - sumCost

    func testSumCostEmptyReturnsZero() async throws {
        let from = Date(timeIntervalSinceNow: -3600)
        let to   = Date()
        let sum  = try await store.sumCost(from: from, to: to)
        XCTAssertEqual(sum, 0.0, accuracy: 0.000001)
    }

    func testSumCostSumsInRange() async throws {
        let base: Int64 = 1_700_000_000
        let from = Date(timeIntervalSince1970: TimeInterval(base))
        let to   = Date(timeIntervalSince1970: TimeInterval(base + 1000))

        try await store.insert(record(cost: 0.01, createdAt: base + 100))
        try await store.insert(record(cost: 0.02, createdAt: base + 200))
        try await store.insert(record(cost: 0.10, createdAt: base - 1))    // outside

        let sum = try await store.sumCost(from: from, to: to)
        XCTAssertEqual(sum, 0.03, accuracy: 0.000001)
    }

    func testSumCostExcludesOutsideRange() async throws {
        let base: Int64 = 1_700_000_000
        let from = Date(timeIntervalSince1970: TimeInterval(base + 500))
        let to   = Date(timeIntervalSince1970: TimeInterval(base + 600))

        try await store.insert(record(cost: 0.99, createdAt: base + 100))   // before
        try await store.insert(record(cost: 0.01, createdAt: base + 550))   // in range

        let sum = try await store.sumCost(from: from, to: to)
        XCTAssertEqual(sum, 0.01, accuracy: 0.000001)
    }

    // MARK: - sumCostForConversation

    func testSumCostForConversationEmptyReturnsZero() async throws {
        let sum = try await store.sumCostForConversation(testConvId)
        XCTAssertEqual(sum, 0.0, accuracy: 0.000001)
    }

    func testSumCostForConversationSumsCorrectly() async throws {
        try await store.insert(record(cost: 0.01))
        try await store.insert(record(cost: 0.02))
        try await store.insert(record(cost: 0.03))

        let sum = try await store.sumCostForConversation(testConvId)
        XCTAssertEqual(sum, 0.06, accuracy: 0.000001)
    }

    func testSumCostForConversationIgnoresOtherConvs() async throws {
        let conv2 = try await TestHelpers.makeConversation(store: convStore, title: "Other")

        try await store.insert(record(convId: testConvId, cost: 0.05))
        try await store.insert(record(convId: conv2.id, cost: 0.99))

        let sum = try await store.sumCostForConversation(testConvId)
        XCTAssertEqual(sum, 0.05, accuracy: 0.000001)
    }

    // MARK: - fetchAll

    func testFetchAllReturnsAllRecords() async throws {
        try await store.insert(record(cost: 0.01))
        try await store.insert(record(cost: 0.02))
        try await store.insert(record(cost: 0.03))

        let all = try await store.fetchAll()
        XCTAssertEqual(all.count, 3)
    }

    func testFetchAllSortedDescending() async throws {
        let base = Int64(Date().timeIntervalSince1970)
        try await store.insert(record(cost: 0.01, createdAt: base + 1))
        try await store.insert(record(cost: 0.03, createdAt: base + 3))
        try await store.insert(record(cost: 0.02, createdAt: base + 2))

        let all = try await store.fetchAll()
        let costs = all.map { $0.estimatedCost }
        XCTAssertEqual(costs.count, 3)
        XCTAssertEqual(costs[0], 0.03, accuracy: 0.000001)
        XCTAssertEqual(costs[1], 0.02, accuracy: 0.000001)
        XCTAssertEqual(costs[2], 0.01, accuracy: 0.000001)
    }

    func testFetchAllEmptyWhenNoRecords() async throws {
        let all = try await store.fetchAll()
        XCTAssertTrue(all.isEmpty)
    }
}

