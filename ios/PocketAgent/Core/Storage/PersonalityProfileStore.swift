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

/// Provides async CRUD access to the `personality_profile` table.
struct PersonalityProfileStore: Sendable {

    private let dbQueue: DatabaseQueue

    /// Creates a store backed by the given database queue.
    init(dbQueue: DatabaseQueue) {
        self.dbQueue = dbQueue
    }

    // MARK: - Read

    /// Returns the current personality profile, or `nil` if none exists.
    func fetch() async throws -> PersonalityProfile? {
        Log.storage.debug("PersonalityProfileStore.fetch")
        do {
            return try await dbQueue.read { db in
                try PersonalityProfile.fetchOne(db)
            }
        } catch {
            Log.storage.error("PersonalityProfileStore.fetch failed: \(error)")
            throw error
        }
    }

    /// Returns the profile with the given ID, or `nil` if not found.
    func fetch(id: String) async throws -> PersonalityProfile? {
        Log.storage.debug("PersonalityProfileStore.fetch: \(id, privacy: .public)")
        do {
            return try await dbQueue.read { db in
                try PersonalityProfile.fetchOne(db, key: id)
            }
        } catch {
            Log.storage.error("PersonalityProfileStore.fetch failed: \(error)")
            throw error
        }
    }

    // MARK: - Write

    /// Inserts a new profile or replaces the existing one.
    func upsert(_ profile: PersonalityProfile) async throws {
        Log.storage.debug("PersonalityProfileStore.upsert: \(profile.id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try profile.save(db)
            }
        } catch {
            Log.storage.error("PersonalityProfileStore.upsert failed: \(error)")
            throw error
        }
    }

    /// Updates an existing profile record.
    func update(_ profile: PersonalityProfile) async throws {
        Log.storage.debug("PersonalityProfileStore.update: \(profile.id, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try profile.update(db)
            }
        } catch {
            Log.storage.error("PersonalityProfileStore.update failed: \(error)")
            throw error
        }
    }

    /// Increments the session count and sets `updated_at` to now.
    func incrementSessionCount(_ profileId: String) async throws {
        Log.storage.debug("PersonalityProfileStore.incrementSessionCount: \(profileId, privacy: .public)")
        do {
            try await dbQueue.write { db in
                try db.execute(
                    sql: """
                        UPDATE personality_profile
                        SET session_count = session_count + 1,
                            updated_at = ?
                        WHERE id = ?
                        """,
                    arguments: [Int64(Date().timeIntervalSince1970), profileId]
                )
            }
        } catch {
            Log.storage.error("PersonalityProfileStore.incrementSessionCount failed: \(error)")
            throw error
        }
    }

    /// Records that a check-in happened now.
    func recordCheckIn(_ profileId: String) async throws {
        Log.storage.debug("PersonalityProfileStore.recordCheckIn: \(profileId, privacy: .public)")
        do {
            let now = Int64(Date().timeIntervalSince1970)
            try await dbQueue.write { db in
                try db.execute(
                    sql: """
                        UPDATE personality_profile
                        SET last_check_in = ?,
                            updated_at = ?
                        WHERE id = ?
                        """,
                    arguments: [now, now, profileId]
                )
            }
        } catch {
            Log.storage.error("PersonalityProfileStore.recordCheckIn failed: \(error)")
            throw error
        }
    }

    /// Deletes all profiles. Primarily used in tests and data-reset flows.
    func deleteAll() async throws {
        Log.storage.debug("PersonalityProfileStore.deleteAll")
        do {
            try await dbQueue.write { db in
                _ = try PersonalityProfile.deleteAll(db)
            }
        } catch {
            Log.storage.error("PersonalityProfileStore.deleteAll failed: \(error)")
            throw error
        }
    }

    /// Deletes the profile with the given ID.
    @discardableResult
    func delete(_ id: String) async throws -> Bool {
        Log.storage.debug("PersonalityProfileStore.delete: \(id, privacy: .public)")
        do {
            return try await dbQueue.write { db in
                try PersonalityProfile.filter(Column("id") == id).deleteAll(db) > 0
            }
        } catch {
            Log.storage.error("PersonalityProfileStore.delete failed: \(error)")
            throw error
        }
    }
}
