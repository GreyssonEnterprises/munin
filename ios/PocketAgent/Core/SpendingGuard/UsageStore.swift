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

// MARK: - UsageStore

/// Provides async CRUD access to the `usage_records` table.
struct UsageStore: Sendable {

    private let dbQueue: DatabaseQueue

    init(dbQueue: DatabaseQueue) {
        self.dbQueue = dbQueue
    }

    // MARK: - Write

    /// Inserts a new usage record.
    func insert(_ record: UsageRecord) async throws {
        Log.storage.debug("UsageStore.insert: \(record.id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try record.insert(db)
            }
        } catch {
            Log.storage.error("UsageStore.insert failed: \(error)")
            throw error
        }
    }

    // MARK: - Read

    /// Fetches all usage records for a specific conversation, sorted by `created_at` ascending.
    func fetchByConversation(_ conversationId: String) async throws -> [UsageRecord] {
        Log.storage.debug("UsageStore.fetchByConversation: \(conversationId, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try UsageRecord
                    .filter(Column("conversation_id") == conversationId)
                    .order(Column("created_at").asc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("UsageStore.fetchByConversation failed: \(error)")
            throw error
        }
    }

    /// Fetches all usage records within a date range (inclusive), sorted by `created_at` ascending.
    func fetchByDateRange(from: Date, to: Date) async throws -> [UsageRecord] {
        let fromEpoch = Int64(from.timeIntervalSince1970)
        let toEpoch   = Int64(to.timeIntervalSince1970)
        do {
            return try await dbQueue.read { db in
                try UsageRecord
                    .filter(Column("created_at") >= fromEpoch)
                    .filter(Column("created_at") <= toEpoch)
                    .order(Column("created_at").asc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("UsageStore.fetchByDateRange failed: \(error)")
            throw error
        }
    }

    /// Fetches all usage records since the given date, sorted ascending.
    func fetchSince(_ date: Date) async throws -> [UsageRecord] {
        let epoch = Int64(date.timeIntervalSince1970)
        do {
            return try await dbQueue.read { db in
                try UsageRecord
                    .filter(Column("created_at") >= epoch)
                    .order(Column("created_at").asc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("UsageStore.fetchSince failed: \(error)")
            throw error
        }
    }

    /// Returns the cost sums for multiple date ranges in a single DB read.
    ///
    /// This avoids multiple round-trips for daily/weekly/monthly limit checks.
    func sumCosts(ranges: [(from: Date, to: Date)]) async throws -> [Double] {
        guard !ranges.isEmpty else { return [] }
        do {
            return try await dbQueue.read { db in
                var results: [Double] = []
                for range in ranges {
                    let fromEpoch = Int64(range.from.timeIntervalSince1970)
                    let toEpoch = Int64(range.to.timeIntervalSince1970)
                    let request = SQLRequest<Double>(
                        sql: """
                        SELECT COALESCE(SUM(estimated_cost), 0.0)
                        FROM usage_records
                        WHERE created_at >= ? AND created_at <= ?
                        """,
                        arguments: [fromEpoch, toEpoch]
                    )
                    results.append(try request.fetchOne(db) ?? 0.0)
                }
                return results
            }
        } catch {
            Log.storage.error("UsageStore.sumCosts(ranges:) failed: \(error)")
            throw error
        }
    }

    /// Returns the sum of `estimated_cost` for all records in the given date range.
    func sumCost(from: Date, to: Date) async throws -> Double {
        let fromEpoch = Int64(from.timeIntervalSince1970)
        let toEpoch   = Int64(to.timeIntervalSince1970)
        do {
            return try await dbQueue.read { db in
                let request = SQLRequest<Double>(
                    sql: """
                    SELECT COALESCE(SUM(estimated_cost), 0.0)
                    FROM usage_records
                    WHERE created_at >= ? AND created_at <= ?
                    """,
                    arguments: [fromEpoch, toEpoch]
                )
                return try request.fetchOne(db) ?? 0.0
            }
        } catch {
            Log.storage.error("UsageStore.sumCost failed: \(error)")
            throw error
        }
    }

    /// Returns total cost for a single conversation.
    func sumCostForConversation(_ conversationId: String) async throws -> Double {
        do {
            return try await dbQueue.read { db in
                let request = SQLRequest<Double>(
                    sql: """
                    SELECT COALESCE(SUM(estimated_cost), 0.0)
                    FROM usage_records
                    WHERE conversation_id = ?
                    """,
                    arguments: [conversationId]
                )
                return try request.fetchOne(db) ?? 0.0
            }
        } catch {
            Log.storage.error("UsageStore.sumCostForConversation failed: \(error)")
            throw error
        }
    }

    /// Deletes every usage record.
    func deleteAll() async throws {
        do {
            try await dbQueue.write { db in
                _ = try UsageRecord.deleteAll(db)
            }
        } catch {
            Log.storage.error("UsageStore.deleteAll failed: \(error)")
            throw error
        }
    }

    /// Returns all records, sorted by `created_at` descending.
    func fetchAll() async throws -> [UsageRecord] {
        do {
            return try await dbQueue.read { db in
                try UsageRecord.order(Column("created_at").desc).fetchAll(db)
            }
        } catch {
            Log.storage.error("UsageStore.fetchAll failed: \(error)")
            throw error
        }
    }
}
