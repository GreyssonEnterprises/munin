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

// MARK: - iCloudStorage

/// Stores ``CrystalizedTopic`` records as JSON files in the app's iCloud
/// ubiquity container under `CrystalizedTopics/{id}.json`.
///
/// Availability is determined by whether the device has an active iCloud
/// account (`ubiquityIdentityToken != nil`).
struct iCloudStorage: KnowledgeStorageProvider, Sendable {

    // MARK: - Properties

    let displayName = "iCloud"

    /// Optional container identifier. `nil` uses the primary container.
    private let containerIdentifier: String?

    // MARK: - Init

    init(containerIdentifier: String? = nil) {
        self.containerIdentifier = containerIdentifier
    }

    // MARK: - KnowledgeStorageProvider

    var isAvailable: Bool {
        get async {
            FileManager.default.ubiquityIdentityToken != nil
        }
    }

    func save(_ topic: CrystalizedTopic) async throws {
        let dir = try containerURL()
        try ensureDirectoryExists(at: dir)
        let url = fileURL(for: topic.id, in: dir)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(topic)
            try data.write(to: url, options: .atomic)
            Log.storage.debug("iCloudStorage.save: \(topic.id, privacy: .public)")
        } catch let error as EncodingError {
            throw KnowledgeStorageError.encodingError(error.localizedDescription)
        } catch {
            throw KnowledgeStorageError.ioError(error.localizedDescription)
        }
    }

    func load(id: String) async throws -> CrystalizedTopic? {
        let dir = try containerURL()
        let url = fileURL(for: id, in: dir)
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
        let dir = try containerURL()
        try ensureDirectoryExists(at: dir)
        let fm = FileManager.default
        let contents: [URL]
        do {
            contents = try fm.contentsOfDirectory(
                at: dir,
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
                    "iCloudStorage.listAll: skipping malformed file \(url.lastPathComponent, privacy: .public): \(error)"
                )
                // Skip corrupted files gracefully.
            } catch {
                throw KnowledgeStorageError.ioError(error.localizedDescription)
            }
        }

        return topics.sorted { $0.lastSynthesized > $1.lastSynthesized }
    }

    @discardableResult
    func delete(id: String) async throws -> Bool {
        let dir = try containerURL()
        let url = fileURL(for: id, in: dir)
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        do {
            try FileManager.default.removeItem(at: url)
            Log.storage.debug("iCloudStorage.delete: \(id, privacy: .public)")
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

    private func containerURL() throws -> URL {
        guard FileManager.default.ubiquityIdentityToken != nil else {
            throw KnowledgeStorageError.providerUnavailable("iCloud is not signed in")
        }
        guard let container = FileManager.default.url(
            forUbiquityContainerIdentifier: containerIdentifier
        ) else {
            throw KnowledgeStorageError.providerUnavailable(
                "iCloud ubiquity container is unavailable"
            )
        }
        return container.appendingPathComponent("CrystalizedTopics", isDirectory: true)
    }

    private func fileURL(for id: String, in directory: URL) -> URL {
        directory.appendingPathComponent("\(id).json")
    }

    private func ensureDirectoryExists(at url: URL) throws {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: url.path) else { return }
        do {
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            throw KnowledgeStorageError.ioError(
                "Failed to create iCloud directory: \(error.localizedDescription)"
            )
        }
    }
}
