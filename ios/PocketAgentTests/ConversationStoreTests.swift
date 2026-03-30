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

final class ConversationStoreTests: XCTestCase {

    private var dbQueue: DatabaseQueue?
    private var store: ConversationStore?

    override func setUp() async throws {
        try await super.setUp()
        let q = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(q)
        dbQueue = q
        store = ConversationStore(dbQueue: q)
    }

    override func tearDown() async throws {
        store = nil
        dbQueue = nil
        try await super.tearDown()
    }

    // MARK: - Helpers

    private func makeStore() throws -> ConversationStore {
        try XCTUnwrap(store, "ConversationStore not initialised in setUp")
    }

    private func makeConversation(title: String? = nil) -> Conversation {
        Conversation(title: title)
    }

    // MARK: - Tests

    func testCreateAndFetchById() async throws {
        let s = try makeStore()
        let conv = makeConversation(title: "Hello world")
        try await s.create(conv)

        let fetched = try await s.fetchById(conv.id)
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.id, conv.id)
        XCTAssertEqual(fetched?.title, "Hello world")
    }

    func testFetchAllReturnsAllConversations() async throws {
        let s = try makeStore()
        try await s.create(makeConversation(title: "A"))
        try await s.create(makeConversation(title: "B"))
        try await s.create(makeConversation(title: "C"))

        let all = try await s.fetchAll()
        XCTAssertEqual(all.count, 3)
    }

    func testFetchAllSortedByUpdatedAtDescending() async throws {
        let s = try makeStore()
        let now = Int64(Date().timeIntervalSince1970)

        let old = Conversation(title: "Old", createdAt: now - 100, updatedAt: now - 100)
        let mid = Conversation(title: "Mid", createdAt: now - 50,  updatedAt: now - 50)
        let new = Conversation(title: "New", createdAt: now,       updatedAt: now)

        // Insert out of order to confirm sorting is applied.
        try await s.create(mid)
        try await s.create(old)
        try await s.create(new)

        let all = try await s.fetchAll()
        XCTAssertEqual(all.map(\.title), ["New", "Mid", "Old"])
    }

    func testUpdateChangesTitle() async throws {
        let s = try makeStore()
        var conv = makeConversation(title: "Original")
        try await s.create(conv)

        conv.title = "Updated"
        try await s.update(conv)

        let fetched = try await s.fetchById(conv.id)
        XCTAssertEqual(fetched?.title, "Updated")
    }

    func testUpdateRefreshesUpdatedAt() async throws {
        let s = try makeStore()
        let originalTime = Int64(Date().timeIntervalSince1970) - 100
        var conv = Conversation(title: "Test", createdAt: originalTime, updatedAt: originalTime)
        try await s.create(conv)

        conv.title = "Changed"
        try await s.update(conv)

        let fetched = try await s.fetchById(conv.id)
        XCTAssertGreaterThan(fetched?.updatedAt ?? 0, originalTime)
    }

    func testDeleteRemovesConversation() async throws {
        let s = try makeStore()
        let conv = makeConversation(title: "Delete me")
        try await s.create(conv)

        let deleted = try await s.delete(conv.id)
        XCTAssertTrue(deleted)

        let fetched = try await s.fetchById(conv.id)
        XCTAssertNil(fetched)
    }

    func testDeleteNonExistentReturnsFalse() async throws {
        let s = try makeStore()
        let deleted = try await s.delete("non-existent-id")
        XCTAssertFalse(deleted)
    }

    func testFetchByIdReturnsNilForMissingId() async throws {
        let s = try makeStore()
        let result = try await s.fetchById("does-not-exist")
        XCTAssertNil(result)
    }

    func testFetchAllEmptyDatabase() async throws {
        let s = try makeStore()
        let all = try await s.fetchAll()
        XCTAssertTrue(all.isEmpty)
    }
}
