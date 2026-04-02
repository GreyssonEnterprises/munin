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

// MARK: - ProviderHealthStore

/// Provides async CRUD access to the `provider_health` table.
struct ProviderHealthStore: Sendable {

    private let dbQueue: DatabaseQueue

    /// Creates a store backed by the given database queue.
    init(dbQueue: DatabaseQueue) {
        self.dbQueue = dbQueue
    }

    // MARK: - Read

    /// Returns the health record for the given provider ID, or `nil` if not found.
    func fetchByProvider(_ providerId: String) async throws -> ProviderHealth? {
        Log.storage.debug("ProviderHealthStore.fetchByProvider: \(providerId, privacy: .public)")
        return try await dbQueue.read { db in
            try ProviderHealth.fetchOne(db, key: providerId)
        }
    }

    /// Returns all provider health records.
    func fetchAll() async throws -> [ProviderHealth] {
        Log.storage.debug("ProviderHealthStore.fetchAll")
        return try await dbQueue.read { db in
            try ProviderHealth.fetchAll(db)
        }
    }

    /// Inserts or replaces the given health record.
    func upsert(_ health: ProviderHealth) async throws {
        Log.storage.debug("ProviderHealthStore.upsert: \(health.providerId, privacy: .public)")
        try await dbQueue.write { db in
            try health.save(db)
        }
    }

    // MARK: - Write

    /// Deletes the health record for the given provider.
    func delete(providerId: String) async throws {
        Log.storage.debug("ProviderHealthStore.delete: \(providerId, privacy: .public)")
        try await dbQueue.write { db in
            try ProviderHealth.deleteOne(db, key: providerId)
        }
    }

    // MARK: - Attempt Recording

    /// Records a successful request with its latency.
    func recordSuccess(providerId: String, latencyMs: Double) async throws {
        try await recordAttempt(providerId: providerId, success: true)
    }

    /// Records a failed request.
    func recordFailure(providerId: String, error: Error) async throws {
        try await recordAttempt(providerId: providerId, success: false)
    }

    /// Records a success or failure attempt for a provider.
    /// Creates a new record if one does not already exist.
    func recordAttempt(providerId: String, success: Bool) async throws {
        Log.storage.debug("ProviderHealthStore.recordAttempt: \(providerId, privacy: .public) success=\(success, privacy: .public)")
        try await dbQueue.write { db in
            if var existing = try ProviderHealth.fetchOne(db, key: providerId) {
                if success { existing.successCount += 1 } else { existing.failureCount += 1 }
                existing.lastChecked = Int64(Date().timeIntervalSince1970)
                try existing.update(db)
            } else {
                let health = ProviderHealth(
                    providerId: providerId,
                    successCount: success ? 1 : 0,
                    failureCount: success ? 0 : 1
                )
                try health.insert(db)
            }
        }
    }
}
