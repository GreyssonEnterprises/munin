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

// MARK: - GoogleDriveAuthProvider

/// Protocol that abstracts Google Drive authentication.
///
/// Concrete implementations can use Google Sign-In, OAuth2, or a mock for
/// testing.
protocol GoogleDriveAuthProvider: Sendable {
    /// Returns a valid access token, or throws if unauthenticated.
    func accessToken() async throws -> String
}

// MARK: - GoogleDriveStorage

/// Stores ``CrystalizedTopic`` records using Google Drive as a backend.
///
/// The current implementation uses a local cache directory for all file I/O.
/// A production implementation would integrate with the Drive REST API using
/// the access token from `GoogleDriveAuthProvider`.
///
/// Cache directory: `<Caches>/GoogleDriveCrystalizedTopics/`
struct GoogleDriveStorage: KnowledgeStorageProvider, Sendable {

    // MARK: - Properties

    let displayName = "Google Drive"

    private let authProvider: any GoogleDriveAuthProvider

    /// Local directory used to cache topics.
    let cacheDirectory: URL

    // MARK: - Init

    init(authProvider: any GoogleDriveAuthProvider, cacheDirectory: URL? = nil) {
        self.authProvider = authProvider
        if let dir = cacheDirectory {
            self.cacheDirectory = dir
        } else {
            let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            self.cacheDirectory = caches.appendingPathComponent(
                "GoogleDriveCrystalizedTopics", isDirectory: true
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
            Log.storage.debug("GoogleDriveStorage.save: \(topic.id, privacy: .public)")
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
                    "GoogleDriveStorage.listAll: skipping \(url.lastPathComponent, privacy: .public): \(error)"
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
            Log.storage.debug("GoogleDriveStorage.delete: \(id, privacy: .public)")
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
                "Failed to create Google Drive cache directory: \(error.localizedDescription)"
            )
        }
    }
}
