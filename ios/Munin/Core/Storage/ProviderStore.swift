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

/// Provides async CRUD access to the `providers` table.
struct ProviderStore: Sendable {

    private let dbQueue: DatabaseQueue

    /// Creates a store backed by the given database queue.
    init(dbQueue: DatabaseQueue) {
        self.dbQueue = dbQueue
    }

    // MARK: - Read

    /// Returns all providers sorted by `created_at` ascending.
    func fetchAll() async throws -> [Provider] {
        Log.storage.debug("ProviderStore.fetchAll")
        do {
            return try await dbQueue.read { db in
                try Provider
                    .order(Column("created_at").asc)
                    .fetchAll(db)
            }
        } catch {
            Log.storage.error("ProviderStore.fetchAll failed: \(error)")
            throw error
        }
    }

    /// Returns the provider with the given ID, or `nil` if not found.
    func fetchById(_ id: String) async throws -> Provider? {
        Log.storage.debug("ProviderStore.fetchById: \(id, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try Provider.fetchOne(db, key: id)
            }
        } catch {
            Log.storage.error("ProviderStore.fetchById failed: \(error)")
            throw error
        }
    }

    // MARK: - Write

    /// Inserts a new provider record.
    func create(_ provider: Provider) async throws {
        Log.storage.debug("ProviderStore.create: \(provider.id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try provider.insert(db)
            }
        } catch {
            Log.storage.error("ProviderStore.create failed: \(error)")
            throw error
        }
    }

    /// Updates an existing provider record.
    func update(_ provider: Provider) async throws {
        Log.storage.debug("ProviderStore.update: \(provider.id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try provider.update(db)
            }
        } catch {
            Log.storage.error("ProviderStore.update failed: \(error)")
            throw error
        }
    }

    /// Inserts or replaces a provider record (upsert semantics).
    func upsert(_ provider: Provider) async throws {
        Log.storage.debug("ProviderStore.upsert: \(provider.id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try provider.save(db)
            }
        } catch {
            Log.storage.error("ProviderStore.upsert failed: \(error)")
            throw error
        }
    }

    /// Deletes the provider with the given ID.
    /// - Returns: `true` if a row was deleted, `false` if not found.
    @discardableResult
    func delete(_ id: String) async throws -> Bool {
        Log.storage.debug("ProviderStore.delete: \(id, privacy: .public)")
        do {
            return try await dbQueue.write { db in
                try Provider
                    .filter(Column("id") == id)
                    .deleteAll(db) > 0
            }
        } catch {
            Log.storage.error("ProviderStore.delete failed: \(error)")
            throw error
        }
    }
}
