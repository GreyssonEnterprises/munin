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

// MARK: - ContentFilterService

/// Actor that chains content filters and applies them to LLM-generated text.
///
/// Filter chain (in order):
/// 1. ``ProviderSafetyFilter`` — trusts provider-side safety; always passes, logs.
/// 2. ``LocalContentFilter`` — on-device pattern matching at the configured sensitivity.
///
/// The service is the single entry point for all content filtering in the app.
/// Inject it into ``AgentLoop`` to filter every assistant response before persistence.
///
/// ## Sensitivity persistence
/// The active sensitivity level is stored in `UserDefaults` under the key
/// ``ContentFilterService/sensitivityKey`` and survives app restarts.
actor ContentFilterService {

    // MARK: - Storage Key

    static let sensitivityKey = "contentFilter.sensitivity"

    // MARK: - Filters

    private let providerFilter = ProviderSafetyFilter()
    private var localFilter: LocalContentFilter

    // MARK: - Init

    /// Creates a service with the given sensitivity level.
    ///
    /// - Parameter sensitivity: Governs how aggressively the local filter acts.
    ///   Defaults to `.standard`.
    init(sensitivity: LocalContentFilter.Sensitivity = .standard) {
        self.localFilter = LocalContentFilter(sensitivity: sensitivity)
    }

    // MARK: - Sensitivity

    /// The currently active local filter sensitivity.
    var sensitivity: LocalContentFilter.Sensitivity {
        localFilter.sensitivity
    }

    /// Updates the local filter sensitivity and persists the choice to `UserDefaults`.
    func setSensitivity(_ sensitivity: LocalContentFilter.Sensitivity) {
        localFilter = LocalContentFilter(sensitivity: sensitivity)
        UserDefaults.standard.set(sensitivity.rawValue, forKey: ContentFilterService.sensitivityKey)
        Log.agent.info("ContentFilterService: sensitivity changed to \(sensitivity.rawValue, privacy: .public)")
    }

    // MARK: - Filtering

    /// Runs the given text through the full filter chain and returns the combined result.
    ///
    /// The provider safety filter runs first (always passes). The local filter
    /// applies keyword/pattern matching at the configured sensitivity level.
    ///
    /// - Parameter text: The complete assistant-generated text to evaluate.
    /// - Returns: `.pass`, `.flagged(reason:)`, or `.blocked(reason:)`.
    func filter(_ text: String) async -> FilterResult {
        guard !text.isEmpty else { return .pass }

        // Stage 1: Provider safety (informational; always .pass).
        _ = await providerFilter.filter(text)

        // Stage 2: Local keyword filter.
        let localResult = await localFilter.filter(text)

        switch localResult {
        case .pass:
            return .pass
        case .flagged(let reason):
            Log.agent.warning("ContentFilterService: flagged — \(reason, privacy: .public)")
            return .flagged(reason: reason)
        case .blocked(let reason):
            Log.agent.warning("ContentFilterService: blocked — \(reason, privacy: .public)")
            return .blocked(reason: reason)
        }
    }

    // MARK: - Factory

    /// Creates a `ContentFilterService` whose sensitivity is loaded from `UserDefaults`.
    ///
    /// Falls back to `.standard` when no persisted value is found.
    static func fromUserDefaults() -> ContentFilterService {
        let rawValue = UserDefaults.standard.string(forKey: sensitivityKey) ?? ""
        let sensitivity = LocalContentFilter.Sensitivity(rawValue: rawValue) ?? .standard
        return ContentFilterService(sensitivity: sensitivity)
    }
}
