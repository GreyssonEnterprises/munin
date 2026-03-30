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

// MARK: - AppDatabase

/// Manages the app's SQLite database, including setup and migrations.
final class AppDatabase: Sendable {

    /// The underlying GRDB database queue.
    let dbQueue: DatabaseQueue

    // MARK: Lifecycle

    /// Opens (or creates) the SQLite database at the given file path.
    ///
    /// Runs all pending GRDB migrations before returning.
    ///
    /// - Parameter path: Absolute file-system path for the `.sqlite` file.
    /// - Throws: A GRDB `DatabaseError` if the file cannot be opened or a
    ///   migration fails.
    init(path: String) throws {
        dbQueue = try DatabaseQueue(path: path)
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(dbQueue)
    }

    /// Creates an in-memory database for unit tests.
    ///
    /// The database is discarded when the instance is deallocated; no file is
    /// written to disk.
    ///
    /// - Returns: A fully migrated `AppDatabase` backed by SQLite in-memory storage.
    /// - Throws: A GRDB `DatabaseError` if migration fails.
    static func inMemory() throws -> AppDatabase {
        let instance = try AppDatabase()
        return instance
    }

    /// Private convenience initialiser that builds an in-memory queue.
    private init() throws {
        dbQueue = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(dbQueue)
    }

    // MARK: Database Path Helper

    /// Returns the default on-device database path inside Application Support.
    ///
    /// Creates the Application Support directory if it does not already exist.
    ///
    /// - Returns: The absolute path to `pocket_agent.sqlite`.
    /// - Throws: A `CocoaError` if the directory cannot be resolved or created.
    static func defaultDatabasePath() throws -> String {
        let fileManager = FileManager.default
        let appSupportURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return appSupportURL
            .appendingPathComponent("pocket_agent.sqlite")
            .path
    }
}
