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
import GRDB
import os

// MARK: - ContentReportStore

/// Provides async CRUD access to locally stored content reports.
///
/// Reports are persisted in a dedicated SQLite database separate from the
/// main app database, ensuring report data is self-contained and can be
/// easily exported or cleared independently.
///
/// ## Usage
/// ```swift
/// let report = ContentReport(
///     messageId: "msg-123",
///     conversationId: "conv-456",
///     category: .inaccurate,
///     notes: "The date given was wrong."
/// )
/// try await ContentReportStore.shared.save(report)
/// ```
actor ContentReportStore: Sendable {

    // MARK: - Shared Singleton

    /// The production store backed by `content_reports.sqlite` in Application Support.
    ///
    /// Returns `nil` if the database cannot be created (e.g., disk full).
    static let shared: ContentReportStore? = try? ContentReportStore.makeDefault()

    // MARK: - Storage

    private let dbQueue: DatabaseQueue

    // MARK: - Init

    /// Creates a store backed by the given database queue and runs the schema migration.
    ///
    /// - Parameter dbQueue: The GRDB queue to use. Pass `DatabaseQueue()` for an in-memory
    ///   database suitable for unit tests.
    init(dbQueue: DatabaseQueue) throws {
        self.dbQueue = dbQueue
        try Self.migrate(dbQueue)
    }

    /// Creates a store backed by the default on-device SQLite file.
    static func makeDefault() throws -> ContentReportStore {
        let fileManager = FileManager.default
        let appSupportURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dbURL = appSupportURL.appendingPathComponent("content_reports.sqlite")
        let dbQueue = try DatabaseQueue(path: dbURL.path)
        return try ContentReportStore(dbQueue: dbQueue)
    }

    /// Creates an in-memory store for unit tests.
    static func inMemory() throws -> ContentReportStore {
        try ContentReportStore(dbQueue: DatabaseQueue())
    }

    // MARK: - Schema Migration

    private static func migrate(_ dbQueue: DatabaseQueue) throws {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1_content_reports") { db in
            try db.create(table: "content_reports") { t in
                t.column("id", .text).primaryKey()
                t.column("message_id", .text).notNull()
                t.column("conversation_id", .text).notNull()
                t.column("category", .text).notNull()
                t.column("notes", .text)
                t.column("created_at", .integer).notNull()
            }
            try db.create(
                index: "idx_content_reports_message",
                on: "content_reports",
                columns: ["message_id"]
            )
            try db.create(
                index: "idx_content_reports_conversation",
                on: "content_reports",
                columns: ["conversation_id"]
            )
        }
        try migrator.migrate(dbQueue)
    }

    // MARK: - Write

    /// Persists a new content report.
    func save(_ report: ContentReport) async throws {
        Log.storage.info("ContentReportStore.save: \(report.id, privacy: .public) category=\(report.category.rawValue, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try report.insert(db)
            }
        } catch {
            Log.storage.error("ContentReportStore.save failed: \(error)")
            throw error
        }
    }

    /// Deletes the report with the given ID. No-op if the ID is not found.
    func delete(id: String) async throws {
        Log.storage.info("ContentReportStore.delete: \(id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                _ = try ContentReport.deleteOne(db, key: id)
            }
        } catch {
            Log.storage.error("ContentReportStore.delete failed: \(error)")
            throw error
        }
    }

    /// Deletes all stored reports.
    func deleteAll() async throws {
        Log.storage.info("ContentReportStore.deleteAll")
        do {
            try await dbQueue.write { db in
                _ = try ContentReport.deleteAll(db)
            }
        } catch {
            Log.storage.error("ContentReportStore.deleteAll failed: \(error)")
            throw error
        }
    }

    // MARK: - Read

    /// Returns all reports sorted newest-first.
    func fetchAll() async throws -> [ContentReport] {
        Log.storage.debug("ContentReportStore.fetchAll")
        do {
            return try await dbQueue.read { db in
                try ContentReport.order(Column("created_at").desc).fetchAll(db)
            }
        } catch {
            Log.storage.error("ContentReportStore.fetchAll failed: \(error)")
            throw error
        }
    }

    /// Returns the report with the given ID, or `nil` if not found.
    func fetch(id: String) async throws -> ContentReport? {
        Log.storage.debug("ContentReportStore.fetch: \(id, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try ContentReport.fetchOne(db, key: id)
            }
        } catch {
            Log.storage.error("ContentReportStore.fetch failed: \(error)")
            throw error
        }
    }

    /// Returns all reports for a specific message ID, sorted newest-first.
    func fetchByMessageId(_ messageId: String) async throws -> [ContentReport] {
        Log.storage.debug("ContentReportStore.fetchByMessageId: \(messageId, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try ContentReport
                    .filter(Column("message_id") == messageId)
                    .order(Column("created_at").desc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("ContentReportStore.fetchByMessageId failed: \(error)")
            throw error
        }
    }

    /// Returns all reports for a specific conversation, sorted newest-first.
    func fetchByConversationId(_ conversationId: String) async throws -> [ContentReport] {
        Log.storage.debug("ContentReportStore.fetchByConversationId: \(conversationId, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try ContentReport
                    .filter(Column("conversation_id") == conversationId)
                    .order(Column("created_at").desc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("ContentReportStore.fetchByConversationId failed: \(error)")
            throw error
        }
    }

    /// Returns the total number of stored reports.
    func count() async throws -> Int {
        Log.storage.debug("ContentReportStore.count")
        do {
            return try await dbQueue.read { db in
                try ContentReport.fetchCount(db)
            }
        } catch {
            Log.storage.error("ContentReportStore.count failed: \(error)")
            throw error
        }
    }
}
