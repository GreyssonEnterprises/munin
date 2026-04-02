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

// MARK: - CatalogEntry

/// A tool listing in the marketplace catalog.
///
/// Fetched from the remote catalog JSON. Contains the tool manifest
/// plus marketplace metadata (rating, install count, featured status).
struct CatalogEntry: Codable, Sendable, Identifiable, Equatable {

    /// Unique identifier (same as manifest.name).
    var id: String { manifest.name }

    /// The tool's full manifest.
    let manifest: ToolManifest

    /// URL to download the tool bundle (future use — Phase 1 uses bundled tools).
    var downloadURL: String?

    /// URL for the tool's icon image.
    var iconURL: String?

    /// Average user rating (1.0–5.0).
    var rating: Double?

    /// Number of ratings submitted.
    var ratingCount: Int?

    /// Total number of installs.
    var installCount: Int?

    /// Whether this tool is featured in the marketplace banner.
    var featured: Bool?

    /// Category for browse filtering.
    var category: ToolCategory?

    enum CodingKeys: String, CodingKey {
        case manifest
        case downloadURL = "download_url"
        case iconURL = "icon_url"
        case rating
        case ratingCount = "rating_count"
        case installCount = "install_count"
        case featured
        case category
    }
}

// MARK: - ToolCategory

/// Categories for organizing tools in the marketplace.
enum ToolCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case productivity
    case utilities
    case developer
    case fun
    case education
    case finance
    case health
    case communication

    var id: String { rawValue }

    /// Human-readable display name.
    var displayName: String {
        switch self {
        case .productivity:   return "Productivity"
        case .utilities:      return "Utilities"
        case .developer:      return "Developer"
        case .fun:            return "Fun"
        case .education:      return "Education"
        case .finance:        return "Finance"
        case .health:         return "Health"
        case .communication:  return "Communication"
        }
    }

    /// SF Symbol name for the category.
    var iconName: String {
        switch self {
        case .productivity:   return "briefcase.fill"
        case .utilities:      return "wrench.and.screwdriver.fill"
        case .developer:      return "chevron.left.forwardslash.chevron.right"
        case .fun:            return "gamecontroller.fill"
        case .education:      return "book.fill"
        case .finance:        return "dollarsign.circle.fill"
        case .health:         return "heart.fill"
        case .communication:  return "bubble.left.and.bubble.right.fill"
        }
    }
}

// MARK: - MarketplaceCatalog

/// The full marketplace catalog response.
struct MarketplaceCatalog: Codable, Sendable {
    /// All available tools.
    let tools: [CatalogEntry]
    /// Catalog version for cache invalidation.
    let version: String?
    /// Timestamp of last catalog update.
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case tools
        case version
        case updatedAt = "updated_at"
    }
}
