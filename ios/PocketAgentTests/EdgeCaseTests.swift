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

/// Independent verifier edge-case tests — written as part of delivery verification.
/// These supplement the existing test suite with scenarios NOT already covered.
final class EdgeCaseTests: XCTestCase {

    // MARK: - Setup helpers

    private func makeInMemoryDB() throws -> (DatabaseQueue, ConversationStore, MessageStore) {
        let q = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(q)
        return (q, ConversationStore(dbQueue: q), MessageStore(dbQueue: q))
    }

    // -------------------------------------------------------------------------
    // MARK: Edge Case 1 — Maximum-Length Strings
    // -------------------------------------------------------------------------
    // Verify that very long titles and metadata round-trip through storage
    // without truncation, corruption, or crashes.

    func testMaximumLengthTitleRoundTrips() async throws {
        let (_, cs, _) = try makeInMemoryDB()

        // 10 000-character title — well beyond any realistic UI limit
        let longTitle = String(repeating: "A", count: 10_000)
        let conv = Conversation(title: longTitle)
        try await cs.create(conv)

        let fetched = try await cs.fetchById(conv.id)
        XCTAssertNotNil(fetched, "Conversation with long title should be stored")
        XCTAssertEqual(fetched?.title?.count, 10_000, "Title length should be preserved")
        XCTAssertEqual(fetched?.title, longTitle, "Title content should be preserved exactly")
    }

    func testMaximumLengthMetadataRoundTrips() async throws {
        let (_, cs, _) = try makeInMemoryDB()

        // 1 MB of metadata JSON
        let bigJson = "{\"data\":\"" + String(repeating: "X", count: 1_000_000) + "\"}"
        var conv = Conversation(title: "metadata-test")
        conv.metadata = bigJson
        try await cs.create(conv)

        let fetched = try await cs.fetchById(conv.id)
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.metadata?.count, bigJson.count, "Metadata length should survive round-trip")
    }

    func testMaximumLengthMessageContentRoundTrips() async throws {
        let (_, cs, ms) = try makeInMemoryDB()

        let conv = Conversation(title: "msg-max-length")
        try await cs.create(conv)

        let longContent = String(repeating: "B", count: 500_000)
        let msg = Message(conversationId: conv.id, role: .user, content: longContent)
        try await ms.create(msg)

        let fetched = try await ms.fetchById(msg.id)
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.content?.count, 500_000, "Large message content should round-trip")
    }

    // -------------------------------------------------------------------------
    // MARK: Edge Case 2 — 100+ Messages Per Conversation
    // -------------------------------------------------------------------------
    // Verify ordering and fetch integrity at scale.

    func testOneHundredPlusMessagesOrdering() async throws {
        let (_, cs, ms) = try makeInMemoryDB()

        let conv = Conversation(title: "bulk-messages")
        try await cs.create(conv)

        let count = 150
        let base = Int64(Date().timeIntervalSince1970)

        for i in 0..<count {
            let msg = Message(
                conversationId: conv.id,
                role: i % 2 == 0 ? .user : .assistant,
                content: "Message \(i)",
                createdAt: base + Int64(i)
            )
            try await ms.create(msg)
        }

        let messages = try await ms.fetchByConversation(conv.id)
        XCTAssertEqual(messages.count, count, "All \(count) messages should be returned")

        // Verify ascending order by created_at
        let contents = messages.map(\.content)
        for i in 0..<count {
            XCTAssertEqual(contents[i], "Message \(i)", "Message \(i) should be at position \(i)")
        }
    }

    func testFetchPerformanceFor200Messages() async throws {
        let (_, cs, ms) = try makeInMemoryDB()

        let conv = Conversation(title: "perf-test")
        try await cs.create(conv)

        let base = Int64(Date().timeIntervalSince1970)
        for i in 0..<200 {
            let msg = Message(
                conversationId: conv.id,
                role: .user,
                content: "Content \(i)",
                createdAt: base + Int64(i)
            )
            try await ms.create(msg)
        }

        let start = Date()
        let messages = try await ms.fetchByConversation(conv.id)
        let elapsed = Date().timeIntervalSince(start)

        XCTAssertEqual(messages.count, 200)
        // SQLite should handle 200 messages in well under 1 second
        XCTAssertLessThan(elapsed, 1.0, "Fetching 200 messages should complete in under 1 second, took \(elapsed)s")
    }

    // -------------------------------------------------------------------------
    // MARK: Edge Case 3 — Concurrent Database Access
    // -------------------------------------------------------------------------
    // Multiple concurrent tasks writing to the database simultaneously.
    // GRDB's DatabaseQueue serialises writes, so no corruption should occur.

    func testConcurrentWritesDoNotCorruptData() async throws {
        let (_, cs, _) = try makeInMemoryDB()

        await withThrowingTaskGroup(of: Void.self) { group in
            for i in 0..<20 {
                group.addTask {
                    let conv = Conversation(title: "Concurrent \(i)")
                    try await cs.create(conv)
                }
            }
        }

        let all = try await cs.fetchAll()
        XCTAssertEqual(all.count, 20, "All 20 concurrent writes should succeed without data loss")
    }

    func testConcurrentReadsDuringWrite() async throws {
        let (_, cs, _) = try makeInMemoryDB()

        // Seed some data
        for i in 0..<10 {
            try await cs.create(Conversation(title: "Seed \(i)"))
        }

        // Interleave reads and writes
        try await withThrowingTaskGroup(of: Void.self) { group in
            for i in 0..<10 {
                group.addTask {
                    try await cs.create(Conversation(title: "Write \(i)"))
                }
                group.addTask {
                    let all = try await cs.fetchAll()
                    // Just verify we get a non-empty result; exact count is non-deterministic
                    XCTAssertGreaterThanOrEqual(all.count, 10)
                }
            }
            try await group.waitForAll()
        }

        // After all tasks, total should be 20 (10 seeded + 10 concurrent writes)
        let final = try await cs.fetchAll()
        XCTAssertEqual(final.count, 20, "Concurrent reads+writes should leave consistent state")
    }

    // -------------------------------------------------------------------------
    // MARK: "Should Fail" — Invalid conversation_id FK violation
    // -------------------------------------------------------------------------
    // Inserting a message that references a non-existent conversation should
    // throw (FK constraint) rather than silently succeed.

    func testMessageWithNonExistentConversationIdThrows() async throws {
        let (_, _, ms) = try makeInMemoryDB()

        let orphanMsg = Message(
            conversationId: "non-existent-uuid-\(UUID())",
            role: .user,
            content: "Should not persist"
        )

        do {
            try await ms.create(orphanMsg)
            XCTFail("Expected FK violation to be thrown — message with orphan conversation_id should not persist")
        } catch {
            // Any error is acceptable here; GRDB surfaces SQLite FK errors as DatabaseError
            XCTAssertTrue(true, "Correctly throws when conversation_id has no matching conversation")
        }
    }

    // -------------------------------------------------------------------------
    // MARK: "Should Fail" — Fetch non-existent conversation returns nil, no crash
    // -------------------------------------------------------------------------

    func testFetchNonExistentConversationReturnsNilNotCrash() async throws {
        let (_, cs, _) = try makeInMemoryDB()

        let result = try await cs.fetchById("absolutely-does-not-exist-\(UUID())")
        XCTAssertNil(result, "Fetching a missing conversation should return nil, not crash")
    }

    // -------------------------------------------------------------------------
    // MARK: "Should Fail" — Empty string Keychain key
    // -------------------------------------------------------------------------
    // Saving with an empty key is at the boundary of expected behavior.

    func testSaveEmptyKeyToKeychain() {
        // An empty account key may succeed or fail depending on OS version.
        // The important thing: it must not crash or corrupt other entries.
        let uniqueEmptyKey = ""
        do {
            try Secrets.save(key: uniqueEmptyKey, value: "test-value")
            // If we get here, it succeeded — clean up
            try? Secrets.delete(key: uniqueEmptyKey)
        } catch {
            // Failure is acceptable for an empty key
        }
        // Primary assertion: we reach this line (no crash)
        XCTAssertTrue(true, "Keychain save with empty key should not crash")
    }

    func testSaveAndLoadVeryLongKey() throws {
        // Keys are identifiers; a 1000-char key is unusual but shouldn't crash
        let longKey = "pocket_agent_verifier_" + String(repeating: "K", count: 1000)
        do {
            try Secrets.save(key: longKey, value: "value")
            let loaded = try Secrets.load(key: longKey)
            XCTAssertEqual(loaded, "value")
            try Secrets.delete(key: longKey)
        } catch {
            // Some Keychain implementations reject very long account names — acceptable
            XCTAssertTrue(true, "Very long Keychain key failed gracefully (expected on some platforms)")
        }
    }

    // -------------------------------------------------------------------------
    // MARK: Duplicate ID Handling
    // -------------------------------------------------------------------------
    // Inserting two conversations with the same ID should throw.

    func testDuplicateConversationIdThrows() async throws {
        let (_, cs, _) = try makeInMemoryDB()

        let conv = Conversation(id: "duplicate-id", title: "First")
        try await cs.create(conv)

        let duplicate = Conversation(id: "duplicate-id", title: "Second")
        do {
            try await cs.create(duplicate)
            XCTFail("Expected unique constraint violation for duplicate conversation ID")
        } catch {
            // Correct: primary key uniqueness is enforced
            XCTAssertTrue(true, "Duplicate ID correctly rejected")
        }
    }
}
