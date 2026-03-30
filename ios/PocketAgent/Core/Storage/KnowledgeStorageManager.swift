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

// MARK: - KnowledgeStorageManager

/// Actor that owns the active ``KnowledgeStorageProvider`` and coordinates
/// provider-to-provider data migrations.
///
/// The active provider is persisted in `UserDefaults` so the user's choice
/// survives app launches. All read/write operations are blocked while a
/// migration is in progress.
actor KnowledgeStorageManager {

    // MARK: - UserDefaults Key

    private static let providerKey = "com.heymunin.knowledgeStorageProvider"

    // MARK: - Properties

    /// All available providers, in display order.
    let availableProviders: [any KnowledgeStorageProvider]

    /// The provider currently used for all CRUD operations.
    private(set) var activeProvider: any KnowledgeStorageProvider

    /// `true` while a provider-to-provider migration is running.
    private(set) var isMigrating: Bool = false

    // MARK: - Init

    /// Creates a manager with the given providers.
    ///
    /// - Parameters:
    ///   - providers: Ordered list of available providers. Must not be empty.
    ///   - defaultProvider: Fallback when no persisted choice exists.
    ///     Defaults to `providers[0]`.
    init(
        providers: [any KnowledgeStorageProvider],
        defaultProvider: (any KnowledgeStorageProvider)? = nil
    ) {
        precondition(!providers.isEmpty, "KnowledgeStorageManager requires at least one provider")
        self.availableProviders = providers

        let savedName = UserDefaults.standard.string(forKey: Self.providerKey)
        if let saved = savedName,
           let match = providers.first(where: { $0.displayName == saved }) {
            self.activeProvider = match
        } else {
            self.activeProvider = defaultProvider ?? providers[0]
        }
    }

    // MARK: - Provider Switching

    /// Switches to a different provider, migrating all data from the current
    /// provider first.
    ///
    /// On migration failure the manager rolls back to the original provider
    /// and rethrows the error.
    ///
    /// - Throws: ``KnowledgeStorageError/migrationInProgress`` if a migration
    ///   is already running.
    func switchProvider(to provider: any KnowledgeStorageProvider) async throws {
        guard provider.displayName != activeProvider.displayName else { return }
        guard !isMigrating else { throw KnowledgeStorageError.migrationInProgress }

        isMigrating = true
        defer { isMigrating = false }

        let previous = activeProvider
        do {
            try await migrateData(from: previous, to: provider)
            activeProvider = provider
            UserDefaults.standard.set(provider.displayName, forKey: Self.providerKey)
            Log.storage.info(
                "KnowledgeStorageManager: switched to \(provider.displayName, privacy: .public)"
            )
        } catch {
            // Rollback — restore the previous provider.
            activeProvider = previous
            Log.storage.error(
                "KnowledgeStorageManager: migration failed, rolled back. \(error)"
            )
            throw error
        }
    }

    // MARK: - CRUD Delegation

    /// Saves a topic using the active provider.
    func save(_ topic: CrystalizedTopic) async throws {
        guard !isMigrating else { throw KnowledgeStorageError.migrationInProgress }
        try await activeProvider.save(topic)
    }

    /// Loads a topic by ID from the active provider.
    func load(id: String) async throws -> CrystalizedTopic? {
        guard !isMigrating else { throw KnowledgeStorageError.migrationInProgress }
        return try await activeProvider.load(id: id)
    }

    /// Lists all topics from the active provider.
    func listAll() async throws -> [CrystalizedTopic] {
        guard !isMigrating else { throw KnowledgeStorageError.migrationInProgress }
        return try await activeProvider.listAll()
    }

    /// Deletes a topic by ID from the active provider.
    @discardableResult
    func delete(id: String) async throws -> Bool {
        guard !isMigrating else { throw KnowledgeStorageError.migrationInProgress }
        return try await activeProvider.delete(id: id)
    }

    /// Searches topics in the active provider.
    func search(query: String) async throws -> [CrystalizedTopic] {
        guard !isMigrating else { throw KnowledgeStorageError.migrationInProgress }
        return try await activeProvider.search(query: query)
    }

    // MARK: - Private

    /// Copies all topics from `source` to `destination`, then removes them
    /// from `source`.
    private func migrateData(
        from source: any KnowledgeStorageProvider,
        to destination: any KnowledgeStorageProvider
    ) async throws {
        let topics = try await source.listAll()
        for topic in topics {
            try await destination.save(topic)
        }
        for topic in topics {
            try await source.delete(id: topic.id)
        }
    }
}
