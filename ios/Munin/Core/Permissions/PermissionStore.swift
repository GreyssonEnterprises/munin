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

/// Async CRUD access to the permissions table.
struct PermissionStore: Sendable {
    private let dbQueue: DatabaseQueue

    init(dbQueue: DatabaseQueue) { self.dbQueue = dbQueue }

    func fetchByCapability(_ capability: DeviceCapability) async throws -> PermissionRecord? {
        try await dbQueue.read { db in
            try PermissionRecord.filter(Column("capability") == capability.rawValue).fetchOne(db)
        }
    }

    func fetchAll() async throws -> [PermissionRecord] {
        try await dbQueue.read { db in try PermissionRecord.fetchAll(db) }
    }

    func upsert(_ record: PermissionRecord) async throws {
        try await dbQueue.write { db in
            // If a record with this capability already exists, reuse its primary key
            // to satisfy the UNIQUE constraint on capability.
            if let existing = try PermissionRecord
                .filter(Column("capability") == record.capability)
                .fetchOne(db) {
                var updated = record
                updated.id = existing.id
                try updated.save(db)
            } else {
                try record.insert(db)
            }
        }
    }
}
