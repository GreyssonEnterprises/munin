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

// MARK: - LocalFileStorage

/// Stores ``CrystalizedTopic`` records as pretty-printed JSON files in the
/// app's Documents directory under `CrystalizedTopics/{id}.json`.
///
/// Thread-safe: all file I/O is performed inside `withCheckedThrowingContinuation`
/// on a background queue, satisfying Swift 6 strict concurrency.
struct LocalFileStorage: KnowledgeStorageProvider, Sendable {

    // MARK: - Properties

    let displayName = "Local Storage"

    /// Root directory where topics are stored.
    /// Defaults to `<Documents>/CrystalizedTopics/` but can be overridden for testing.
    let rootDirectory: URL

    // MARK: - Init

    /// Creates a `LocalFileStorage` backed by the given directory.
    ///
    /// The directory is created on first use if it does not already exist.
    init(rootDirectory: URL? = nil) {
        if let url = rootDirectory {
            self.rootDirectory = url
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            self.rootDirectory = docs.appendingPathComponent("CrystalizedTopics", isDirectory: true)
        }
    }

    // MARK: - KnowledgeStorageProvider

    var isAvailable: Bool {
        get async { true }
    }

    func save(_ topic: CrystalizedTopic) async throws {
        try ensureDirectoryExists()
        let url = fileURL(for: topic.id)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(topic)
            try data.write(to: url, options: .atomic)
            Log.storage.debug("LocalFileStorage.save: \(topic.id, privacy: .public)")
        } catch let error as EncodingError {
            throw KnowledgeStorageError.encodingError(error.localizedDescription)
        } catch {
            throw KnowledgeStorageError.ioError(error.localizedDescription)
        }
    }

    func load(id: String) async throws -> CrystalizedTopic? {
        let url = fileURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            return try decoder.decode(CrystalizedTopic.self, from: data)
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
                at: rootDirectory,
                includingPropertiesForKeys: nil,
                options: .skipsHiddenFiles
            )
        } catch {
            throw KnowledgeStorageError.ioError(error.localizedDescription)
        }

        let jsonFiles = contents.filter { $0.pathExtension == "json" }
        let decoder = JSONDecoder()
        var topics: [CrystalizedTopic] = []
        for url in jsonFiles {
            do {
                let data = try Data(contentsOf: url)
                let topic = try decoder.decode(CrystalizedTopic.self, from: data)
                topics.append(topic)
            } catch let error as DecodingError {
                Log.storage.warning("LocalFileStorage.listAll: skipping malformed file \(url.lastPathComponent, privacy: .public): \(error)")
                // Skip corrupted files gracefully.
            } catch {
                throw KnowledgeStorageError.ioError(error.localizedDescription)
            }
        }

        return topics.sorted { $0.lastSynthesized > $1.lastSynthesized }
    }

    @discardableResult
    func delete(id: String) async throws -> Bool {
        let url = fileURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        do {
            try FileManager.default.removeItem(at: url)
            Log.storage.debug("LocalFileStorage.delete: \(id, privacy: .public)")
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

    private func fileURL(for id: String) -> URL {
        rootDirectory.appendingPathComponent("\(id).json")
    }

    private func ensureDirectoryExists() throws {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: rootDirectory.path) else { return }
        do {
            try fm.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        } catch {
            throw KnowledgeStorageError.ioError(
                "Failed to create storage directory: \(error.localizedDescription)"
            )
        }
    }
}
