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

// MARK: - Provider

/// Configuration for an LLM provider (e.g. OpenAI, Anthropic).
struct Provider: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "providers"
    var id: String
    /// Provider type identifier, e.g. "openai", "anthropic".
    var type: String
    /// Human-readable display name.
    var name: String
    /// Optional custom base URL for self-hosted or proxy deployments.
    var baseUrl: String?
    /// Default model identifier for this provider.
    var defaultModel: String?
    /// JSON-encoded provider-specific configuration.
    var config: String?
    var createdAt: Int64

    init(
        id: String = UUID().uuidString,
        type: String,
        name: String,
        baseUrl: String? = nil,
        defaultModel: String? = nil,
        config: String? = nil,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.type = type
        self.name = name
        self.baseUrl = baseUrl
        self.defaultModel = defaultModel
        self.config = config
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id
        case type
        case name
        case baseUrl       = "base_url"
        case defaultModel  = "default_model"
        case config
        case createdAt     = "created_at"
    }
}
