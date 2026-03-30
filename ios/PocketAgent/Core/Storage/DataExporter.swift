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

import Foundation
import os

// MARK: - DataExporter

/// Exports all user data to a single JSON payload for GDPR data-portability requests.
///
/// The export includes:
/// - All conversations and their messages.
/// - All memories.
/// - All knowledge-graph entities and relationships.
/// - Non-sensitive settings (API keys are **never** included).
///
/// API keys stored in the Keychain are excluded by design; they are not
/// user-generated data and re-exporting them would be a security risk.
struct DataExporter: Sendable {

    // MARK: - Export Models

    /// The root export envelope written to disk as JSON.
    struct ExportedData: Codable, Sendable {
        /// ISO 8601 timestamp of when the export was created.
        let exportedAt: String
        /// App version at time of export.
        let appVersion: String
        let conversations: [ExportedConversation]
        let memories: [ExportedMemory]
        let knowledgeGraph: ExportedKnowledgeGraph
    }

    /// A single conversation with all its messages inline.
    struct ExportedConversation: Codable, Sendable {
        let id: String
        let title: String?
        let createdAt: Int64
        let updatedAt: Int64
        let messages: [ExportedMessage]
    }

    /// A single message within an exported conversation.
    struct ExportedMessage: Codable, Sendable {
        let id: String
        let role: String
        let content: String?
        let createdAt: Int64
    }

    /// A single extracted memory record.
    struct ExportedMemory: Codable, Sendable {
        let id: String
        let type: String
        let content: String
        let importance: Double
        let isVault: Bool
        let createdAt: Int64
    }

    /// The full knowledge graph as flat entity and relationship arrays.
    struct ExportedKnowledgeGraph: Codable, Sendable {
        let entities: [ExportedEntity]
        let relationships: [ExportedRelationship]
    }

    /// A single knowledge-graph entity node.
    struct ExportedEntity: Codable, Sendable {
        let id: String
        let name: String
        let entityType: String
        let createdAt: Int64
    }

    /// A single knowledge-graph edge.
    struct ExportedRelationship: Codable, Sendable {
        let id: String
        let sourceEntityId: String
        let targetEntityId: String
        let relationshipType: String
        let createdAt: Int64
    }

    // MARK: - Dependencies

    private let conversationStore: ConversationStore
    private let messageStore: MessageStore
    private let memoryStore: MemoryStore
    private let knowledgeGraphStore: KnowledgeGraphStore

    // MARK: - Init

    /// Creates an exporter backed by the given stores.
    ///
    /// - Parameters:
    ///   - conversationStore: Source for conversation records.
    ///   - messageStore: Source for message records.
    ///   - memoryStore: Source for memory records.
    ///   - knowledgeGraphStore: Source for entity and relationship records.
    init(
        conversationStore: ConversationStore,
        messageStore: MessageStore,
        memoryStore: MemoryStore,
        knowledgeGraphStore: KnowledgeGraphStore
    ) {
        self.conversationStore = conversationStore
        self.messageStore = messageStore
        self.memoryStore = memoryStore
        self.knowledgeGraphStore = knowledgeGraphStore
    }

    // MARK: - Export

    /// Gathers all user data and encodes it as pretty-printed JSON.
    ///
    /// - Returns: A UTF-8 JSON `Data` payload ready to share or write to disk.
    /// - Throws: A GRDB error if any store query fails, or an encoding error
    ///   if JSON serialisation fails.
    func export() async throws -> Data {
        async let conversations = buildConversationExports()
        async let memories = buildMemoryExports()
        async let graph = buildGraphExport()

        let formatter = ISO8601DateFormatter()
        let envelope = ExportedData(
            exportedAt: formatter.string(from: Date()),
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown",
            conversations: try await conversations,
            memories: try await memories,
            knowledgeGraph: try await graph
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(envelope)
    }

    /// Writes the export JSON to the system's temporary directory and returns the URL.
    ///
    /// The file is named `pocket_agent_export_<unix-timestamp>.json`. The caller
    /// is responsible for deleting the file after sharing.
    ///
    /// - Returns: A file `URL` pointing to the written export.
    /// - Throws: A file-system error if writing fails, or any error from ``export()``.
    func exportToTemporaryFile() async throws -> URL {
        let data = try await export()
        let timestamp = Int64(Date().timeIntervalSince1970)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("pocket_agent_export_\(timestamp).json")
        try data.write(to: url, options: .atomic)
        Log.storage.info("DataExporter: wrote \(data.count, privacy: .public) bytes to \(url.lastPathComponent, privacy: .public)")
        return url
    }

    // MARK: - Private Builders

    private func buildConversationExports() async throws -> [ExportedConversation] {
        let conversations = try await conversationStore.fetchAll()
        let allMessages = try await messageStore.fetchAll()

        // Group messages by conversationId for O(1) lookup.
        var messagesByConversation: [String: [Message]] = [:]
        for msg in allMessages {
            messagesByConversation[msg.conversationId, default: []].append(msg)
        }

        return conversations.map { conv in
            let msgs = (messagesByConversation[conv.id] ?? []).map { msg in
                ExportedMessage(
                    id: msg.id,
                    role: msg.role.rawValue,
                    content: msg.content,
                    createdAt: msg.createdAt
                )
            }
            return ExportedConversation(
                id: conv.id,
                title: conv.title,
                createdAt: conv.createdAt,
                updatedAt: conv.updatedAt,
                messages: msgs
            )
        }
    }

    private func buildMemoryExports() async throws -> [ExportedMemory] {
        let memories = try await memoryStore.fetchAll()
        return memories.map { mem in
            ExportedMemory(
                id: mem.id,
                type: mem.type.rawValue,
                content: mem.content,
                importance: mem.importance,
                isVault: mem.isVault,
                createdAt: mem.createdAt
            )
        }
    }

    private func buildGraphExport() async throws -> ExportedKnowledgeGraph {
        async let entities = knowledgeGraphStore.fetchAllEntities()
        async let relationships = knowledgeGraphStore.fetchAllRelationships()

        let exportedEntities = try await entities.map { entity in
            ExportedEntity(
                id: entity.id,
                name: entity.name,
                entityType: entity.entityType.rawValue,
                createdAt: entity.createdAt
            )
        }

        let exportedRelationships = try await relationships.map { rel in
            ExportedRelationship(
                id: rel.id,
                sourceEntityId: rel.sourceEntityId,
                targetEntityId: rel.targetEntityId,
                relationshipType: rel.relationshipType.rawValue,
                createdAt: rel.createdAt
            )
        }

        return ExportedKnowledgeGraph(
            entities: exportedEntities,
            relationships: exportedRelationships
        )
    }
}
