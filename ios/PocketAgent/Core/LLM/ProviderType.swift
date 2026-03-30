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

// MARK: - ProviderType

/// The supported LLM providers.
enum ProviderType: String, CaseIterable, Sendable {
    case openai    = "openai"
    case anthropic = "anthropic"
    case google    = "google"

    /// Human-readable display name.
    var displayName: String {
        switch self {
        case .openai:    return "OpenAI"
        case .anthropic: return "Anthropic"
        case .google:    return "Google (Gemini)"
        }
    }

    /// Available model identifiers for this provider.
    var models: [String] {
        switch self {
        case .openai:
            return ["gpt-4o", "gpt-4o-mini", "gpt-3.5-turbo"]
        case .anthropic:
            return ["claude-sonnet-4-20250514", "claude-haiku-3-5-20241022", "claude-opus-4-20250514"]
        case .google:
            return ["gemini-3.1-pro", "gemini-3.1-flash", "gemini-2.5-pro", "gemini-2.5-flash"]
        }
    }

    /// The default model when the provider is first configured.
    var defaultModel: String {
        switch self {
        case .openai:    return "gpt-4o"
        case .anthropic: return "claude-sonnet-4-20250514"
        case .google:    return "gemini-3.1-pro"
        }
    }

    /// Keychain key used to store the API key for this provider.
    var keychainKey: String {
        "provider_\(rawValue)_apikey"
    }

    /// Default base URL for the provider's API.
    ///
    /// Force-unwrap is safe here: these are hardcoded string literals that are
    /// always valid URLs. Used as the fallback when no custom URL is configured.
    var defaultBaseURL: URL {
        switch self {
        case .openai:    return URL(string: "https://api.openai.com")!
        case .anthropic: return URL(string: "https://api.anthropic.com")!
        case .google:    return URL(string: "https://generativelanguage.googleapis.com")!
        }
    }
}
