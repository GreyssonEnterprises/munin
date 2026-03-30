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

final class ProviderHealthStoreTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var store: ProviderHealthStore!

    override func setUp() async throws {
        try await super.setUp()
        let q = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(q)
        dbQueue = q
        store = ProviderHealthStore(dbQueue: q)
    }

    override func tearDown() async throws {
        store = nil
        dbQueue = nil
        try await super.tearDown()
    }

    // MARK: - recordAttempt

    func testRecordSuccess() async throws {
        try await store.recordAttempt(providerId: "openai", success: true)
        let health = try await store.fetchByProvider("openai")
        XCTAssertNotNil(health)
        XCTAssertEqual(health?.successCount, 1)
        XCTAssertEqual(health?.failureCount, 0)
    }

    func testRecordFailure() async throws {
        try await store.recordAttempt(providerId: "openai", success: false)
        let health = try await store.fetchByProvider("openai")
        XCTAssertNotNil(health)
        XCTAssertEqual(health?.successCount, 0)
        XCTAssertEqual(health?.failureCount, 1)
    }

    func testMultipleAttempts() async throws {
        try await store.recordAttempt(providerId: "anthropic", success: true)
        try await store.recordAttempt(providerId: "anthropic", success: true)
        try await store.recordAttempt(providerId: "anthropic", success: true)
        try await store.recordAttempt(providerId: "anthropic", success: false)

        let health = try await store.fetchByProvider("anthropic")
        XCTAssertEqual(health?.successCount, 3)
        XCTAssertEqual(health?.failureCount, 1)
    }

    // MARK: - healthScore

    func testHealthScore() async throws {
        try await store.recordAttempt(providerId: "openai", success: true)
        try await store.recordAttempt(providerId: "openai", success: true)
        try await store.recordAttempt(providerId: "openai", success: true)
        try await store.recordAttempt(providerId: "openai", success: false)

        let health = try await store.fetchByProvider("openai")
        XCTAssertEqual(health?.healthScore ?? 0, 0.75, accuracy: 0.001)
    }

    func testHealthScoreEmpty() {
        // No records → 1.0 (unknown = healthy)
        let health = ProviderHealth(providerId: "new-provider", successCount: 0, failureCount: 0)
        XCTAssertEqual(health.healthScore, 1.0)
    }

    func testHealthScoreZero() {
        let health = ProviderHealth(providerId: "dead-provider", successCount: 0, failureCount: 5)
        XCTAssertEqual(health.healthScore, 0.0)
    }

    func testHealthScorePerfect() {
        let health = ProviderHealth(providerId: "perfect-provider", successCount: 10, failureCount: 0)
        XCTAssertEqual(health.healthScore, 1.0)
    }

    // MARK: - fetchByProvider

    func testFetchByProvider() async throws {
        let inserted = ProviderHealth(providerId: "openai", successCount: 5, failureCount: 1)
        try await store.upsert(inserted)

        let fetched = try await store.fetchByProvider("openai")
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.providerId, "openai")
        XCTAssertEqual(fetched?.successCount, 5)
    }

    func testFetchByProviderMissing() async throws {
        let fetched = try await store.fetchByProvider("nonexistent")
        XCTAssertNil(fetched)
    }

    // MARK: - upsert

    func testUpsert() async throws {
        var health = ProviderHealth(providerId: "openai", successCount: 1, failureCount: 0)
        try await store.upsert(health)

        health.successCount = 10
        try await store.upsert(health)

        let fetched = try await store.fetchByProvider("openai")
        XCTAssertEqual(fetched?.successCount, 10)
    }

    func testUpsertNewRecord() async throws {
        let health = ProviderHealth(providerId: "new-provider", successCount: 3, failureCount: 2)
        try await store.upsert(health)

        let fetched = try await store.fetchByProvider("new-provider")
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.successCount, 3)
        XCTAssertEqual(fetched?.failureCount, 2)
    }

    // MARK: - fetchAll

    func testFetchAll() async throws {
        try await store.upsert(ProviderHealth(providerId: "openai"))
        try await store.upsert(ProviderHealth(providerId: "anthropic"))
        try await store.upsert(ProviderHealth(providerId: "local"))

        let all = try await store.fetchAll()
        XCTAssertEqual(all.count, 3)
        let ids = Set(all.map(\.providerId))
        XCTAssertTrue(ids.contains("openai"))
        XCTAssertTrue(ids.contains("anthropic"))
        XCTAssertTrue(ids.contains("local"))
    }

    // MARK: - Migration

    func testMigrationCreatesTable() async throws {
        // If setUp succeeded without throwing, the table was created correctly.
        // Verify we can write and read without errors.
        let health = ProviderHealth(providerId: "test", successCount: 0, failureCount: 0)
        try await store.upsert(health)
        let fetched = try await store.fetchByProvider("test")
        XCTAssertNotNil(fetched)
    }

    func testLastCheckedUpdatesOnRecord() async throws {
        let before = Int64(Date().timeIntervalSince1970)
        try await store.recordAttempt(providerId: "openai", success: true)
        let after = Int64(Date().timeIntervalSince1970)

        let health = try await store.fetchByProvider("openai")
        let lastChecked = try XCTUnwrap(health?.lastChecked)
        XCTAssertGreaterThanOrEqual(lastChecked, before)
        XCTAssertLessThanOrEqual(lastChecked, after + 1)
    }
}
