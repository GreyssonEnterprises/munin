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

// MARK: - InstalledToolStore

/// Manages CRUD operations for installed marketplace tools.
///
/// Backed by the `installed_tools` SQLite table. Thread-safe via GRDB's
/// built-in serialization.
struct InstalledToolStore: Sendable {

    private let dbQueue: DatabaseQueue

    // MARK: - Init

    init(dbQueue: DatabaseQueue) {
        self.dbQueue = dbQueue
    }

    // MARK: - Fetch

    /// Returns all installed tools, sorted by name.
    func fetchAll() throws -> [InstalledTool] {
        try dbQueue.read { db in
            try InstalledTool
                .order(InstalledTool.Columns.name)
                .fetchAll(db)
        }
    }

    /// Returns all enabled installed tools.
    func fetchEnabled() throws -> [InstalledTool] {
        try dbQueue.read { db in
            try InstalledTool
                .filter(InstalledTool.Columns.enabled == true)
                .order(InstalledTool.Columns.name)
                .fetchAll(db)
        }
    }

    /// Returns a specific installed tool by name, or nil if not installed.
    func fetch(name: String) throws -> InstalledTool? {
        try dbQueue.read { db in
            try InstalledTool.fetchOne(db, key: name)
        }
    }

    /// Returns whether a tool with the given name is installed.
    func isInstalled(name: String) throws -> Bool {
        try fetch(name: name) != nil
    }

    // MARK: - Install / Update

    /// Inserts or replaces an installed tool record.
    func save(_ tool: InstalledTool) throws {
        try dbQueue.write { db in
            try tool.save(db)
        }
    }

    // MARK: - Uninstall

    /// Removes an installed tool by name.
    ///
    /// - Returns: `true` if the tool was found and deleted.
    @discardableResult
    func delete(name: String) throws -> Bool {
        try dbQueue.write { db in
            try InstalledTool.deleteOne(db, key: name)
        }
    }

    // MARK: - Enable/Disable

    /// Toggles the enabled state of an installed tool.
    func setEnabled(_ enabled: Bool, name: String) throws {
        try dbQueue.write { db in
            if var tool = try InstalledTool.fetchOne(db, key: name) {
                tool.enabled = enabled
                tool.updatedAt = Int64(Date().timeIntervalSince1970)
                try tool.update(db)
            }
        }
    }

    // MARK: - Rating

    /// Sets the user's local rating for an installed tool.
    func setRating(_ rating: Int, name: String) throws {
        let clamped = max(1, min(5, rating))
        try dbQueue.write { db in
            if var tool = try InstalledTool.fetchOne(db, key: name) {
                tool.userRating = clamped
                tool.updatedAt = Int64(Date().timeIntervalSince1970)
                try tool.update(db)
            }
        }
    }

    // MARK: - Count

    /// Returns the total number of installed tools.
    func count() throws -> Int {
        try dbQueue.read { db in
            try InstalledTool.fetchCount(db)
        }
    }
}
