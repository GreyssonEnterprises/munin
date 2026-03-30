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

// MARK: - SyncChangeTracker

/// Tracks local changes that need to be synced to the cloud.
///
/// Uses UserDefaults to store the last-synced version per entity type.
/// Local writes increment the sync version; pending changes are those
/// with a version higher than the last-synced version.
struct SyncChangeTracker: Sendable {

    /// UserDefaults key prefix for last-synced versions.
    private static let keyPrefix = "cloud_sync_last_version_"

    /// Returns the last-synced version for the given entity type.
    ///
    /// - Parameter entityType: The sync entity type.
    /// - Returns: The last-synced version, or 0 if never synced.
    func lastSyncedVersion(for entityType: SyncEntityType) -> Int64 {
        let key = Self.keyPrefix + entityType.rawValue
        return Int64(UserDefaults.standard.integer(forKey: key))
    }

    /// Updates the last-synced version for the given entity type.
    ///
    /// - Parameters:
    ///   - version: The new last-synced version.
    ///   - entityType: The sync entity type.
    func setLastSyncedVersion(_ version: Int64, for entityType: SyncEntityType) {
        let key = Self.keyPrefix + entityType.rawValue
        UserDefaults.standard.set(Int(version), forKey: key)
        Log.storage.debug("SyncChangeTracker: set lastSyncedVersion=\(version, privacy: .public) for \(entityType.rawValue, privacy: .public)")
    }

    /// Resets all last-synced versions to 0, forcing a full re-sync.
    func resetAll() {
        for entityType in SyncEntityType.allCases {
            let key = Self.keyPrefix + entityType.rawValue
            UserDefaults.standard.removeObject(forKey: key)
        }
        Log.storage.info("SyncChangeTracker: reset all sync versions")
    }
}
