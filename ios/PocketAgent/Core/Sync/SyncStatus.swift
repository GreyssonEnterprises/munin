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

// MARK: - SyncStatus

/// Represents the current state of the cloud sync system.
enum SyncStatus: Sendable, Equatable {
    /// Sync is idle — no active operations.
    case idle
    /// Sync is actively in progress.
    case syncing(progress: Double)
    /// Sync completed successfully at the given date.
    case lastSynced(Date)
    /// Sync encountered an error.
    case error(String)
    /// Sync is disabled by the user.
    case disabled

    /// A human-readable description of the current sync status.
    var displayText: String {
        switch self {
        case .idle:
            return "Ready"
        case .syncing(let progress):
            let pct = Int(progress * 100)
            return "Syncing… \(pct)%"
        case .lastSynced(let date):
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .abbreviated
            return "Synced \(formatter.localizedString(for: date, relativeTo: Date()))"
        case .error(let message):
            return "Error: \(message)"
        case .disabled:
            return "Disabled"
        }
    }
}
