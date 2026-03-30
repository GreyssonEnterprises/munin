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

// MARK: - ProviderSafetyFilter

/// An intentional pass-through filter that defers to LLM provider safety systems.
///
/// **Design Decision**: This filter always returns `.pass` *by design*. It is NOT
/// a stub or TODO — it is the deliberate first stage of a layered content filtering
/// pipeline defined in ``ContentFilterService``.
///
/// ## Rationale
///
/// Both OpenAI and Anthropic enforce content policies at the API level — harmful
/// content is rejected before it ever reaches the app (HTTP 400/moderation flags).
/// This filter acknowledges that existing provider-side enforcement by logging
/// that the layer is active and passing text through to the next stage.
///
/// ## Filter Chain Architecture
///
/// ```
/// User Input
///   → ProviderSafetyFilter (this) — trusts provider-side enforcement, always .pass
///   → LocalContentFilter           — on-device keyword/pattern enforcement
///   → Final result
/// ```
///
/// Downstream ``LocalContentFilter`` adds configurable on-device enforcement
/// (standard/strict sensitivity) as the second line of defense.
///
/// ## When This Would Change
///
/// If Munin adds support for providers that lack built-in content moderation
/// (e.g. self-hosted open-source models), this filter should be extended to
/// call an external moderation API (e.g. OpenAI Moderation endpoint) for
/// those specific provider types.
struct ProviderSafetyFilter: ContentFilter {

    func filter(_ text: String) async -> FilterResult {
        Log.agent.debug("ProviderSafetyFilter: provider-side safety active (\(text.count, privacy: .public) chars)")
        // Intentionally passes all text — provider-side safety is the enforcement layer here.
        // See class-level documentation for rationale and architecture.
        return .pass
    }
}
