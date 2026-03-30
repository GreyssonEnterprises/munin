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

import XCTest
import GRDB
@testable import PocketAgent

// MARK: - TestHelpers

/// Shared utilities for Munin tests.
enum TestHelpers {

    /// Creates an in-memory database with all migrations applied.
    static func makeDatabase() throws -> DatabaseQueue {
        let dbQueue = try DatabaseQueue()
        var migrator = DatabaseMigrator()
        AppDatabase.registerMigrations(&migrator)
        try migrator.migrate(dbQueue)
        return dbQueue
    }

    /// Creates core stores from an in-memory database.
    static func makeStores(dbQueue: DatabaseQueue) -> (ConversationStore, MessageStore, ProviderStore) {
        (
            ConversationStore(dbQueue: dbQueue),
            MessageStore(dbQueue: dbQueue),
            ProviderStore(dbQueue: dbQueue)
        )
    }

    /// Creates Phase 3 memory-related stores from an in-memory database.
    static func makeMemoryStores(dbQueue: DatabaseQueue) -> (MemoryStore, KnowledgeGraphStore, SummaryStore) {
        (
            MemoryStore(dbQueue: dbQueue),
            KnowledgeGraphStore(dbQueue: dbQueue),
            SummaryStore(dbQueue: dbQueue)
        )
    }

    /// Creates a test conversation and returns it.
    @discardableResult
    static func makeConversation(store: ConversationStore, title: String = "Test") async throws -> Conversation {
        let conv = Conversation(title: title)
        try await store.create(conv)
        return conv
    }
}
