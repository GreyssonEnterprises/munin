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

final class MessageStoreTests: XCTestCase {

    private var dbQueue: DatabaseQueue?
    private var convStore: ConversationStore?
    private var msgStore: MessageStore?

    override func setUp() async throws {
        try await super.setUp()
        let q = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(q)
        dbQueue = q
        convStore = ConversationStore(dbQueue: q)
        msgStore  = MessageStore(dbQueue: q)
    }

    override func tearDown() async throws {
        msgStore  = nil
        convStore = nil
        dbQueue   = nil
        try await super.tearDown()
    }

    // MARK: - Helpers

    private func makeStores() throws -> (ConversationStore, MessageStore) {
        let cs = try XCTUnwrap(convStore, "ConversationStore not initialised in setUp")
        let ms = try XCTUnwrap(msgStore,  "MessageStore not initialised in setUp")
        return (cs, ms)
    }

    private func makeConversation() -> Conversation {
        Conversation(title: "Test Conversation")
    }

    private func makeMessage(conversationId: String, role: Message.Role = .user, content: String = "Hello") -> Message {
        Message(conversationId: conversationId, role: role, content: content)
    }

    // MARK: - Tests

    func testCreateAndFetchById() async throws {
        let (cs, ms) = try makeStores()
        let conv = makeConversation()
        try await cs.create(conv)

        let msg = makeMessage(conversationId: conv.id, content: "Hello!")
        try await ms.create(msg)

        let fetched = try await ms.fetchById(msg.id)
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.id, msg.id)
        XCTAssertEqual(fetched?.content, "Hello!")
    }

    func testFetchByConversationReturnsCorrectMessages() async throws {
        let (cs, ms) = try makeStores()
        let conv1 = makeConversation()
        let conv2 = makeConversation()
        try await cs.create(conv1)
        try await cs.create(conv2)

        try await ms.create(makeMessage(conversationId: conv1.id, content: "Conv1 Msg1"))
        try await ms.create(makeMessage(conversationId: conv1.id, content: "Conv1 Msg2"))
        try await ms.create(makeMessage(conversationId: conv2.id, content: "Conv2 Msg1"))

        let messages = try await ms.fetchByConversation(conv1.id)
        XCTAssertEqual(messages.count, 2)
        XCTAssertTrue(messages.allSatisfy { $0.conversationId == conv1.id })
    }

    func testFetchByConversationOrderedByCreatedAtAscending() async throws {
        let (cs, ms) = try makeStores()
        let conv = makeConversation()
        try await cs.create(conv)

        let now = Int64(Date().timeIntervalSince1970)
        let msg1 = Message(conversationId: conv.id, role: .user,      content: "First",  createdAt: now)
        let msg2 = Message(conversationId: conv.id, role: .assistant, content: "Second", createdAt: now + 1)
        let msg3 = Message(conversationId: conv.id, role: .user,      content: "Third",  createdAt: now + 2)

        // Insert in reverse order to verify sort is applied.
        try await ms.create(msg3)
        try await ms.create(msg1)
        try await ms.create(msg2)

        let messages = try await ms.fetchByConversation(conv.id)
        XCTAssertEqual(messages.map(\.content), ["First", "Second", "Third"])
    }

    func testDeleteMessage() async throws {
        let (cs, ms) = try makeStores()
        let conv = makeConversation()
        try await cs.create(conv)

        let msg = makeMessage(conversationId: conv.id)
        try await ms.create(msg)

        let deleted = try await ms.delete(msg.id)
        XCTAssertTrue(deleted)

        let fetched = try await ms.fetchById(msg.id)
        XCTAssertNil(fetched)
    }

    func testDeleteNonExistentReturnsFalse() async throws {
        let (_, ms) = try makeStores()
        let deleted = try await ms.delete("no-such-id")
        XCTAssertFalse(deleted)
    }

    func testCascadeDeleteWhenConversationIsDeleted() async throws {
        let (cs, ms) = try makeStores()
        let conv = makeConversation()
        try await cs.create(conv)

        try await ms.create(makeMessage(conversationId: conv.id))
        try await ms.create(makeMessage(conversationId: conv.id))

        // Deleting the conversation should cascade to its messages.
        try await cs.delete(conv.id)

        let remaining = try await ms.fetchByConversation(conv.id)
        XCTAssertTrue(remaining.isEmpty)
    }

    func testDeleteAllByConversationId() async throws {
        let (cs, ms) = try makeStores()
        let conv = makeConversation()
        try await cs.create(conv)

        try await ms.create(makeMessage(conversationId: conv.id))
        try await ms.create(makeMessage(conversationId: conv.id))

        let count = try await ms.deleteAll(conversationId: conv.id)
        XCTAssertEqual(count, 2)

        let remaining = try await ms.fetchByConversation(conv.id)
        XCTAssertTrue(remaining.isEmpty)
    }

    func testMessagesHaveCorrectRoles() async throws {
        let (cs, ms) = try makeStores()
        let conv = makeConversation()
        try await cs.create(conv)

        try await ms.create(makeMessage(conversationId: conv.id, role: .user,      content: "Hi"))
        try await ms.create(makeMessage(conversationId: conv.id, role: .assistant, content: "Hello"))

        let messages = try await ms.fetchByConversation(conv.id)
        XCTAssertEqual(messages.map(\.role), [.user, .assistant])
    }
}
