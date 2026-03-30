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

// MARK: - DataExporterTests

final class DataExporterTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var conversationStore: ConversationStore!
    private var messageStore: MessageStore!
    private var memoryStore: MemoryStore!
    private var knowledgeGraphStore: KnowledgeGraphStore!
    private var exporter: DataExporter!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue             = try TestHelpers.makeDatabase()
        conversationStore   = ConversationStore(dbQueue: dbQueue)
        messageStore        = MessageStore(dbQueue: dbQueue)
        memoryStore         = MemoryStore(dbQueue: dbQueue)
        knowledgeGraphStore = KnowledgeGraphStore(dbQueue: dbQueue)
        exporter = DataExporter(
            conversationStore:   conversationStore,
            messageStore:        messageStore,
            memoryStore:         memoryStore,
            knowledgeGraphStore: knowledgeGraphStore
        )
    }

    override func tearDown() async throws {
        exporter            = nil
        knowledgeGraphStore = nil
        memoryStore         = nil
        messageStore        = nil
        conversationStore   = nil
        dbQueue             = nil
        try await super.tearDown()
    }

    // MARK: - Helpers

    private func decodeExport(_ data: Data) throws -> DataExporter.ExportedData {
        try JSONDecoder().decode(DataExporter.ExportedData.self, from: data)
    }

    private func makeConversation(title: String = "Chat") async throws -> Conversation {
        let conv = Conversation(title: title)
        try await conversationStore.create(conv)
        return conv
    }

    private func makeMessage(conversationId: String, role: Message.Role = .user, content: String = "Hello") async throws -> Message {
        let msg = Message(conversationId: conversationId, role: role, content: content)
        try await messageStore.create(msg)
        return msg
    }

    private func makeMemory(content: String = "Test fact", isVault: Bool = false) async throws -> Memory {
        let mem = Memory(type: .general, content: content, importance: 0.5, isVault: isVault)
        try await memoryStore.create(mem)
        return mem
    }

    private func makeEntity(name: String = "Alice") async throws -> KnowledgeEntity {
        let entity = KnowledgeEntity(name: name, entityType: .person)
        try await knowledgeGraphStore.createEntity(entity)
        return entity
    }

    private func makeRelationship(sourceId: String, targetId: String) async throws -> EntityRelationship {
        let rel = EntityRelationship(sourceEntityId: sourceId, targetEntityId: targetId, relationshipType: .knows)
        try await knowledgeGraphStore.createRelationship(rel)
        return rel
    }

    // MARK: - Empty Database

    func testExportEmptyDatabaseProducesValidJSON() async throws {
        let data = try await exporter.export()
        XCTAssertFalse(data.isEmpty)
        let envelope = try decodeExport(data)
        XCTAssertTrue(envelope.conversations.isEmpty)
        XCTAssertTrue(envelope.memories.isEmpty)
        XCTAssertTrue(envelope.knowledgeGraph.entities.isEmpty)
        XCTAssertTrue(envelope.knowledgeGraph.relationships.isEmpty)
    }

    func testExportEmptyDatabaseHasMetadata() async throws {
        let data = try await exporter.export()
        let envelope = try decodeExport(data)
        XCTAssertFalse(envelope.exportedAt.isEmpty)
        XCTAssertFalse(envelope.appVersion.isEmpty)
    }

    // MARK: - exportedAt Timestamp

    func testExportedAtIsISO8601() async throws {
        let before = Date()
        let data   = try await exporter.export()
        let after  = Date()
        let envelope = try decodeExport(data)

        let formatter = ISO8601DateFormatter()
        let exported  = try XCTUnwrap(formatter.date(from: envelope.exportedAt))
        XCTAssertGreaterThanOrEqual(exported, before.addingTimeInterval(-1))
        XCTAssertLessThanOrEqual(exported, after.addingTimeInterval(1))
    }

    // MARK: - Conversations

    func testSingleConversationAppears() async throws {
        let conv = try await makeConversation(title: "My Chat")
        let envelope = try decodeExport(try await exporter.export())

        XCTAssertEqual(envelope.conversations.count, 1)
        let exported = envelope.conversations[0]
        XCTAssertEqual(exported.id,    conv.id)
        XCTAssertEqual(exported.title, "My Chat")
    }

    func testMultipleConversationsAllAppear() async throws {
        try await makeConversation(title: "Alpha")
        try await makeConversation(title: "Beta")
        try await makeConversation(title: "Gamma")

        let envelope = try decodeExport(try await exporter.export())
        XCTAssertEqual(envelope.conversations.count, 3)
    }

    func testConversationTimestampsArePreserved() async throws {
        let conv = try await makeConversation()
        let envelope = try decodeExport(try await exporter.export())
        let exported = try XCTUnwrap(envelope.conversations.first)
        XCTAssertEqual(exported.createdAt, conv.createdAt)
        XCTAssertEqual(exported.updatedAt, conv.updatedAt)
    }

    // MARK: - Messages

    func testMessagesGroupedInsideCorrectConversation() async throws {
        let conv1 = try await makeConversation(title: "Conv1")
        let conv2 = try await makeConversation(title: "Conv2")
        try await makeMessage(conversationId: conv1.id, role: .user,      content: "Hi")
        try await makeMessage(conversationId: conv1.id, role: .assistant, content: "Hello")
        try await makeMessage(conversationId: conv2.id, role: .user,      content: "Hey")

        let envelope = try decodeExport(try await exporter.export())
        let e1 = try XCTUnwrap(envelope.conversations.first { $0.id == conv1.id })
        let e2 = try XCTUnwrap(envelope.conversations.first { $0.id == conv2.id })
        XCTAssertEqual(e1.messages.count, 2)
        XCTAssertEqual(e2.messages.count, 1)
    }

    func testMessageRoleIsPreserved() async throws {
        let conv = try await makeConversation()
        try await makeMessage(conversationId: conv.id, role: .assistant, content: "AI says hi")

        let envelope = try decodeExport(try await exporter.export())
        let msg = try XCTUnwrap(envelope.conversations.first?.messages.first)
        XCTAssertEqual(msg.role, "assistant")
        XCTAssertEqual(msg.content, "AI says hi")
    }

    func testConversationWithNoMessagesExportsEmpty() async throws {
        try await makeConversation()
        let envelope = try decodeExport(try await exporter.export())
        let exported = try XCTUnwrap(envelope.conversations.first)
        XCTAssertTrue(exported.messages.isEmpty)
    }

    // MARK: - Memories

    func testSingleMemoryAppears() async throws {
        let mem = try await makeMemory(content: "User dislikes jazz")
        let envelope = try decodeExport(try await exporter.export())

        XCTAssertEqual(envelope.memories.count, 1)
        let exported = envelope.memories[0]
        XCTAssertEqual(exported.id,      mem.id)
        XCTAssertEqual(exported.content, "User dislikes jazz")
        XCTAssertFalse(exported.isVault)
    }

    func testVaultMemoryIsIncludedInExport() async throws {
        // Vault memories are USER DATA — they must be exported for GDPR portability.
        try await makeMemory(content: "Secret preference", isVault: true)
        let envelope = try decodeExport(try await exporter.export())
        XCTAssertEqual(envelope.memories.count, 1)
        XCTAssertTrue(envelope.memories[0].isVault)
    }

    func testMemoryImportanceIsPreserved() async throws {
        let mem = Memory(type: .preference, content: "Likes tea", importance: 0.9, isVault: false)
        try await memoryStore.create(mem)

        let envelope = try decodeExport(try await exporter.export())
        let exported = try XCTUnwrap(envelope.memories.first)
        XCTAssertEqual(exported.importance, 0.9, accuracy: 0.001)
        XCTAssertEqual(exported.type, "preference")
    }

    // MARK: - Knowledge Graph

    func testEntityAppearsInExport() async throws {
        let entity = try await makeEntity(name: "Bob")
        let envelope = try decodeExport(try await exporter.export())

        XCTAssertEqual(envelope.knowledgeGraph.entities.count, 1)
        let exported = envelope.knowledgeGraph.entities[0]
        XCTAssertEqual(exported.id,   entity.id)
        XCTAssertEqual(exported.name, "Bob")
        XCTAssertEqual(exported.entityType, "person")
    }

    func testRelationshipAppearsInExport() async throws {
        let alice = try await makeEntity(name: "Alice")
        let bob   = try await makeEntity(name: "Bob")
        let rel   = try await makeRelationship(sourceId: alice.id, targetId: bob.id)

        let envelope = try decodeExport(try await exporter.export())
        XCTAssertEqual(envelope.knowledgeGraph.relationships.count, 1)
        let exported = envelope.knowledgeGraph.relationships[0]
        XCTAssertEqual(exported.id,               rel.id)
        XCTAssertEqual(exported.sourceEntityId,   alice.id)
        XCTAssertEqual(exported.targetEntityId,   bob.id)
        XCTAssertEqual(exported.relationshipType, "knows")
    }

    // MARK: - Full Dataset Round-trip

    func testFullDatasetExportRoundtrip() async throws {
        let conv = try await makeConversation(title: "Round-trip")
        try await makeMessage(conversationId: conv.id, role: .user, content: "Ping")
        try await makeMemory(content: "Fact A")
        try await makeMemory(content: "Fact B", isVault: true)
        let alice = try await makeEntity(name: "Alice")
        let bob   = try await makeEntity(name: "Bob")
        try await makeRelationship(sourceId: alice.id, targetId: bob.id)

        let envelope = try decodeExport(try await exporter.export())
        XCTAssertEqual(envelope.conversations.count,                  1)
        XCTAssertEqual(envelope.conversations[0].messages.count,      1)
        XCTAssertEqual(envelope.memories.count,                       2)
        XCTAssertEqual(envelope.knowledgeGraph.entities.count,        2)
        XCTAssertEqual(envelope.knowledgeGraph.relationships.count,   1)
    }

    // MARK: - Temporary File

    func testExportToTemporaryFileCreatesFile() async throws {
        let url = try await exporter.exportToTemporaryFile()
        defer { try? FileManager.default.removeItem(at: url) }

        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(url.pathExtension, "json")
    }

    func testExportToTemporaryFileContainsValidJSON() async throws {
        try await makeConversation(title: "File test")
        let url = try await exporter.exportToTemporaryFile()
        defer { try? FileManager.default.removeItem(at: url) }

        let data = try Data(contentsOf: url)
        let envelope = try decodeExport(data)
        XCTAssertEqual(envelope.conversations.count, 1)
    }

    func testExportJSONIsPrettyPrinted() async throws {
        let data   = try await exporter.export()
        let string = try XCTUnwrap(String(data: data, encoding: .utf8))
        // Pretty-printed JSON has newlines.
        XCTAssertTrue(string.contains("\n"))
    }
}
