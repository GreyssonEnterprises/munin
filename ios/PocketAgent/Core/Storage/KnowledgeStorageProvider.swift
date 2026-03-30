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

// MARK: - KnowledgeStorageError

/// Errors that can be thrown by any ``KnowledgeStorageProvider``.
enum KnowledgeStorageError: Error, Sendable {
    /// The storage provider is not available (e.g. iCloud not signed in).
    case providerUnavailable(String)
    /// A file-system or network I/O error occurred.
    case ioError(String)
    /// JSON encoding or decoding failed.
    case encodingError(String)
    /// A migration between providers is currently in progress; retry later.
    case migrationInProgress
}

// MARK: - KnowledgeStorageProvider

/// Protocol that every storage back-end must conform to.
///
/// Implementations are responsible for persisting ``CrystalizedTopic`` values.
/// All methods are `async throws` so that implementors can safely perform I/O
/// on any executor.
protocol KnowledgeStorageProvider: Sendable {

    /// Human-readable name shown in the Settings UI (e.g. "iCloud", "Dropbox").
    var displayName: String { get }

    /// `true` when the provider is currently usable (e.g. signed in, reachable).
    var isAvailable: Bool { get async }

    /// Persist a ``CrystalizedTopic``, overwriting any existing record with the
    /// same `id`.
    func save(_ topic: CrystalizedTopic) async throws

    /// Load a single topic by its `id`.
    ///
    /// - Returns: The topic, or `nil` if no record exists for `id`.
    func load(id: String) async throws -> CrystalizedTopic?

    /// Return all stored topics, sorted by `lastSynthesized` descending.
    func listAll() async throws -> [CrystalizedTopic]

    /// Delete the topic with the given `id`.
    ///
    /// - Returns: `true` if the topic existed and was deleted, `false` if it
    ///   was not found.
    @discardableResult
    func delete(id: String) async throws -> Bool

    /// Simple full-text search over `title` and `content`.
    ///
    /// - Parameter query: The search string (case-insensitive).
    /// - Returns: All topics whose `title` or `content` contains `query`.
    func search(query: String) async throws -> [CrystalizedTopic]
}
