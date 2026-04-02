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

// MARK: - InstalledTool

/// Represents a tool installed from the marketplace.
///
/// Persisted in the `installed_tools` SQLite table via GRDB.
struct InstalledTool: Codable, FetchableRecord, PersistableRecord, Sendable, Identifiable, Equatable {

    static let databaseTableName = "installed_tools"

    /// Unique identifier (same as manifest.name).
    var id: String { name }

    /// Tool name (primary key, matches manifest.name).
    let name: String

    /// Serialized manifest JSON.
    let manifestJSON: String

    /// When the tool was installed (Unix epoch seconds).
    let installedAt: Int64

    /// When the tool was last updated (Unix epoch seconds).
    var updatedAt: Int64

    /// Whether the tool is currently enabled and registered with the agent.
    var enabled: Bool

    /// User's local rating (1–5), or nil if unrated.
    var userRating: Int?

    /// Category (cached from catalog).
    var category: String?

    /// Tool version (cached from manifest for quick display).
    var version: String

    enum Columns {
        static let name = Column(CodingKeys.name)
        static let manifestJSON = Column(CodingKeys.manifestJSON)
        static let installedAt = Column(CodingKeys.installedAt)
        static let updatedAt = Column(CodingKeys.updatedAt)
        static let enabled = Column(CodingKeys.enabled)
        static let userRating = Column(CodingKeys.userRating)
        static let category = Column(CodingKeys.category)
        static let version = Column(CodingKeys.version)
    }

    // MARK: - Convenience Init

    /// Creates an InstalledTool from a manifest and optional category.
    init(manifest: ToolManifest, category: String? = nil) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(manifest)
        guard let json = String(data: data, encoding: .utf8) else {
            throw InstalledToolError.encodingFailed
        }
        self.name = manifest.name
        self.manifestJSON = json
        self.installedAt = Int64(Date().timeIntervalSince1970)
        self.updatedAt = self.installedAt
        self.enabled = true
        self.userRating = nil
        self.category = category
        self.version = manifest.version
    }

    /// Internal memberwise init for GRDB decoding and tests.
    init(
        name: String,
        manifestJSON: String,
        installedAt: Int64,
        updatedAt: Int64,
        enabled: Bool,
        userRating: Int?,
        category: String?,
        version: String
    ) {
        self.name = name
        self.manifestJSON = manifestJSON
        self.installedAt = installedAt
        self.updatedAt = updatedAt
        self.enabled = enabled
        self.userRating = userRating
        self.category = category
        self.version = version
    }

    /// Decodes the stored manifest JSON back to a ``ToolManifest``.
    func decodedManifest() throws -> ToolManifest {
        guard let data = manifestJSON.data(using: .utf8) else {
            throw InstalledToolError.decodingFailed
        }
        return try JSONDecoder().decode(ToolManifest.self, from: data)
    }
}

// MARK: - InstalledToolError

enum InstalledToolError: LocalizedError {
    case encodingFailed
    case decodingFailed

    var errorDescription: String? {
        switch self {
        case .encodingFailed: return "Failed to encode tool manifest to JSON"
        case .decodingFailed: return "Failed to decode tool manifest from JSON"
        }
    }
}
