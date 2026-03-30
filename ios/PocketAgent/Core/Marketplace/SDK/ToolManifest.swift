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

// MARK: - ToolManifest

/// Declares a third-party tool's identity, capabilities, and requirements.
///
/// This is the Swift mirror of `tool-manifest.schema.json`. Every marketplace
/// tool must provide a valid manifest, either bundled as JSON or embedded in code.
///
/// ## Example
/// ```swift
/// let manifest = ToolManifest(
///     name: "unit_converter",
///     version: "1.0.0",
///     description: "Convert between common measurement units",
///     parameters: .object(properties: [
///         "value": .init(type: .number, description: "The numeric value to convert"),
///         "from": .init(type: .string, description: "Source unit"),
///         "to": .init(type: .string, description: "Target unit")
///     ], required: ["value", "from", "to"])
/// )
/// ```
struct ToolManifest: Codable, Sendable, Equatable {

    /// Unique tool identifier — lowercase, underscores, 3–50 chars.
    let name: String

    /// Semantic version string (e.g. "1.0.0").
    let version: String

    /// Human-readable description (max 500 chars). Shown to users and LLM.
    let description: String

    /// Tool author information.
    var author: ToolAuthor?

    /// SPDX license identifier. Defaults to "MIT".
    var license: String?

    /// Device capabilities this tool requires.
    var permissions: [ToolPermission]?

    /// JSON Schema string defining the tool's input parameters.
    let parameters: String

    /// JSON Schema string defining the tool's output shape.
    var returns: String?

    /// Platforms this tool supports.
    var platforms: [ToolPlatform]?

    /// Minimum Munin app version required.
    var minAppVersion: String?

    /// Sandbox resource constraints.
    var sandbox: ToolSandboxConfig?

    /// Searchable tags for marketplace discovery.
    var tags: [String]?

    /// Tool homepage URL.
    var homepage: String?

    /// Source repository URL.
    var repository: String?
}

// MARK: - ToolAuthor

/// Metadata about a tool's author.
struct ToolAuthor: Codable, Sendable, Equatable {
    let name: String
    var email: String?
    var url: String?
}

// MARK: - ToolPermission

/// Device capabilities a tool can request access to.
///
/// Maps to the `DeviceCapability` enum used by the existing permission system.
enum ToolPermission: String, Codable, Sendable, CaseIterable {
    case location
    case contacts
    case calendar
    case reminders
    case camera
    case photoLibrary
    case microphone
    case network
}

// MARK: - ToolPlatform

/// Supported platforms.
enum ToolPlatform: String, Codable, Sendable {
    case ios
    case android
}

// MARK: - ToolSandboxConfig

/// Sandbox resource limits for tool execution.
struct ToolSandboxConfig: Codable, Sendable, Equatable {
    /// Whether the tool needs outbound network access. Default: false.
    var network: Bool?
    /// Whether the tool needs filesystem access. Default: false.
    var filesystem: Bool?
    /// Maximum memory allocation in MB (1–512, default 50).
    var maxMemoryMB: Int?

    /// The effective network access flag, defaulting to `false`.
    var effectiveNetwork: Bool { network ?? false }
    /// The effective memory limit in MB, defaulting to 50.
    var effectiveMaxMemoryMB: Int { min(max(maxMemoryMB ?? 50, 1), 512) }
}

// MARK: - Manifest Validation

extension ToolManifest {

    /// Validates the manifest against business rules.
    ///
    /// - Throws: ``ToolManifestError`` if validation fails.
    func validate() throws {
        // Name: 3-50 chars, lowercase + underscores only.
        let namePattern = /^[a-z][a-z0-9_]{2,49}$/
        guard name.wholeMatch(of: namePattern) != nil else {
            throw ToolManifestError.invalidName(name)
        }

        // Version: semver.
        let semverPattern = /^\d+\.\d+\.\d+$/
        guard version.wholeMatch(of: semverPattern) != nil else {
            throw ToolManifestError.invalidVersion(version)
        }

        // Description: non-empty, max 500 chars.
        guard !description.isEmpty, description.count <= 500 else {
            throw ToolManifestError.invalidDescription
        }

        // Parameters: must be valid JSON.
        guard let data = parameters.data(using: .utf8),
              (try? JSONSerialization.jsonObject(with: data)) != nil else {
            throw ToolManifestError.invalidParameters
        }

        // Tags: max 10, each max 30 chars.
        if let tags = tags {
            guard tags.count <= 10 else {
                throw ToolManifestError.tooManyTags(tags.count)
            }
            for tag in tags where tag.count > 30 {
                throw ToolManifestError.tagTooLong(tag)
            }
        }

        // MinAppVersion: semver if present.
        if let minVer = minAppVersion {
            guard minVer.wholeMatch(of: semverPattern) != nil else {
                throw ToolManifestError.invalidVersion(minVer)
            }
        }
    }
}

// MARK: - ToolManifestError

/// Errors encountered when validating a ``ToolManifest``.
enum ToolManifestError: LocalizedError, Equatable {
    case invalidName(String)
    case invalidVersion(String)
    case invalidDescription
    case invalidParameters
    case tooManyTags(Int)
    case tagTooLong(String)

    var errorDescription: String? {
        switch self {
        case .invalidName(let name):
            return "Invalid tool name '\(name)': must be 3-50 lowercase chars with underscores"
        case .invalidVersion(let version):
            return "Invalid version '\(version)': must be semantic version (e.g. 1.0.0)"
        case .invalidDescription:
            return "Description must be 1-500 characters"
        case .invalidParameters:
            return "Parameters must be a valid JSON Schema object"
        case .tooManyTags(let count):
            return "Too many tags (\(count)): maximum is 10"
        case .tagTooLong(let tag):
            return "Tag '\(tag)' exceeds 30 character limit"
        }
    }
}
