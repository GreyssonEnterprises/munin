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

// MARK: - DropboxAuthProvider

/// Protocol that abstracts Dropbox authentication.
///
/// Concrete implementations can use the Dropbox SDK, OAuth2, or a mock for
/// testing.
protocol DropboxAuthProvider: Sendable {
    /// Returns a valid access token, or throws if unauthenticated.
    func accessToken() async throws -> String
}

// MARK: - DropboxStorage

/// Stores ``CrystalizedTopic`` records using Dropbox as a backend.
///
/// The current implementation uses a local cache directory for all file I/O.
/// A production implementation would integrate with the Dropbox API using the
/// access token from `DropboxAuthProvider`.
///
/// Cache directory: `<Caches>/DropboxCrystalizedTopics/`
struct DropboxStorage: KnowledgeStorageProvider, Sendable {

    // MARK: - Properties

    let displayName = "Dropbox"

    private let authProvider: any DropboxAuthProvider

    /// Local directory used to cache topics.
    let cacheDirectory: URL

    // MARK: - Init

    init(authProvider: any DropboxAuthProvider, cacheDirectory: URL? = nil) {
        self.authProvider = authProvider
        if let dir = cacheDirectory {
            self.cacheDirectory = dir
        } else {
            let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            self.cacheDirectory = caches.appendingPathComponent(
                "DropboxCrystalizedTopics", isDirectory: true
            )
        }
    }

    // MARK: - KnowledgeStorageProvider

    var isAvailable: Bool {
        get async {
            do {
                _ = try await authProvider.accessToken()
                return true
            } catch {
                return false
            }
        }
    }

    func save(_ topic: CrystalizedTopic) async throws {
        _ = try await authProvider.accessToken()
        try ensureDirectoryExists()
        let url = cacheURL(for: topic.id)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(topic)
            try data.write(to: url, options: .atomic)
            Log.storage.debug("DropboxStorage.save: \(topic.id, privacy: .public)")
        } catch let error as EncodingError {
            throw KnowledgeStorageError.encodingError(error.localizedDescription)
        } catch {
            throw KnowledgeStorageError.ioError(error.localizedDescription)
        }
    }

    func load(id: String) async throws -> CrystalizedTopic? {
        let url = cacheURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(CrystalizedTopic.self, from: data)
        } catch let error as DecodingError {
            throw KnowledgeStorageError.encodingError(error.localizedDescription)
        } catch {
            throw KnowledgeStorageError.ioError(error.localizedDescription)
        }
    }

    func listAll() async throws -> [CrystalizedTopic] {
        try ensureDirectoryExists()
        let fm = FileManager.default
        let contents: [URL]
        do {
            contents = try fm.contentsOfDirectory(
                at: cacheDirectory,
                includingPropertiesForKeys: nil,
                options: .skipsHiddenFiles
            )
        } catch {
            throw KnowledgeStorageError.ioError(error.localizedDescription)
        }

        let decoder = JSONDecoder()
        var topics: [CrystalizedTopic] = []
        for url in contents.filter({ $0.pathExtension == "json" }) {
            do {
                let data = try Data(contentsOf: url)
                let topic = try decoder.decode(CrystalizedTopic.self, from: data)
                topics.append(topic)
            } catch let error as DecodingError {
                Log.storage.warning(
                    "DropboxStorage.listAll: skipping \(url.lastPathComponent, privacy: .public): \(error)"
                )
            } catch {
                throw KnowledgeStorageError.ioError(error.localizedDescription)
            }
        }

        return topics.sorted { $0.lastSynthesized > $1.lastSynthesized }
    }

    @discardableResult
    func delete(id: String) async throws -> Bool {
        let url = cacheURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        do {
            try FileManager.default.removeItem(at: url)
            Log.storage.debug("DropboxStorage.delete: \(id, privacy: .public)")
            return true
        } catch {
            throw KnowledgeStorageError.ioError(error.localizedDescription)
        }
    }

    func search(query: String) async throws -> [CrystalizedTopic] {
        let all = try await listAll()
        let lower = query.lowercased()
        return all.filter {
            $0.title.lowercased().contains(lower) ||
            $0.content.lowercased().contains(lower)
        }
    }

    // MARK: - Private Helpers

    private func cacheURL(for id: String) -> URL {
        cacheDirectory.appendingPathComponent("\(id).json")
    }

    private func ensureDirectoryExists() throws {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: cacheDirectory.path) else { return }
        do {
            try fm.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        } catch {
            throw KnowledgeStorageError.ioError(
                "Failed to create Dropbox cache directory: \(error.localizedDescription)"
            )
        }
    }
}
