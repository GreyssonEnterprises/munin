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

/// Async access to the audit_log table.
struct AuditStore: Sendable {
    private let dbQueue: DatabaseQueue

    init(dbQueue: DatabaseQueue) { self.dbQueue = dbQueue }

    func create(_ entry: AuditEntry) async throws {
        try await dbQueue.write { db in try entry.insert(db) }
    }

    func fetchRange(from start: Int64, to end: Int64) async throws -> [AuditEntry] {
        try await dbQueue.read { db in
            try AuditEntry
                .filter(Column("created_at") >= start && Column("created_at") <= end)
                .order(Column("created_at").desc)
                .fetchAll(db)
        }
    }

    func fetchByCapability(_ capability: DeviceCapability, limit: Int = 50) async throws -> [AuditEntry] {
        try await dbQueue.read { db in
            try AuditEntry
                .filter(Column("capability") == capability.rawValue)
                .order(Column("created_at").desc)
                .limit(limit)
                .fetchAll(db)
        }
    }

    func deleteOlderThan(_ timestamp: Int64) async throws {
        try await dbQueue.write { db in
            _ = try AuditEntry.filter(Column("created_at") < timestamp).deleteAll(db)
        }
    }

    /// Deletes every entry in the audit log.
    func deleteAll() async throws {
        try await dbQueue.write { db in
            _ = try AuditEntry.deleteAll(db)
        }
    }
}
