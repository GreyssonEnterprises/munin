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

// MARK: - ScheduledTaskStore

/// Provides async CRUD access to the `scheduled_tasks` table.
struct ScheduledTaskStore: Sendable {

    private let dbQueue: DatabaseQueue

    init(dbQueue: DatabaseQueue) {
        self.dbQueue = dbQueue
    }

    // MARK: - Read

    /// Fetches all tasks, ordered by creation date descending.
    func fetchAll() async throws -> [ScheduledTask] {
        Log.storage.debug("ScheduledTaskStore.fetchAll")
        return try await dbQueue.read { db in
            try ScheduledTask.order(Column("created_at").desc).fetchAll(db)
        }
    }

    /// Fetches enabled tasks whose `next_run` is at or before `timestamp`.
    func fetchDue(before timestamp: Int64) async throws -> [ScheduledTask] {
        Log.storage.debug("ScheduledTaskStore.fetchDue before=\(timestamp)")
        return try await dbQueue.read { db in
            try ScheduledTask
                .filter(Column("enabled") == true)
                .filter(Column("next_run") != nil)
                .filter(Column("next_run") <= timestamp)
                .fetchAll(db)
        }
    }

    // MARK: - Write

    /// Inserts a new scheduled task.
    func create(_ task: ScheduledTask) async throws {
        Log.storage.debug("ScheduledTaskStore.create id=\(task.id)")
        try await dbQueue.write { db in try task.insert(db) }
    }

    /// Updates an existing scheduled task.
    func update(_ task: ScheduledTask) async throws {
        Log.storage.debug("ScheduledTaskStore.update id=\(task.id)")
        try await dbQueue.write { db in try task.update(db) }
    }

    /// Deletes the task with the given id. Returns `true` if a row was deleted.
    @discardableResult
    func delete(_ id: String) async throws -> Bool {
        Log.storage.debug("ScheduledTaskStore.delete id=\(id)")
        return try await dbQueue.write { db in
            try ScheduledTask.filter(Column("id") == id).deleteAll(db) > 0
        }
    }
}
