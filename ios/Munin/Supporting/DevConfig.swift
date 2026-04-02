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

// MARK: - DevConfig

/// Development-only configuration helpers.
///
/// Pre-seeds API keys and provider configuration for debug builds so developers
/// can skip onboarding and test specific providers immediately.
///
/// ⚠️ This file is compiled in DEBUG builds only (guarded by `#if DEBUG`).
/// The API key is read from the `MUNIN_GOOGLE_API_KEY` environment variable
/// set in the Xcode scheme, so no secrets are committed to source control.
enum DevConfig {

    #if DEBUG

    /// Pre-seeds the Keychain with a Google Gemini API key for local testing.
    ///
    /// Call once at app launch (e.g. in `AppState.init` or the `@main` App body).
    /// Safe to call repeatedly — overwrites any existing value.
    ///
    /// The key is read from the `MUNIN_GOOGLE_API_KEY` environment variable.
    /// Set it in the Xcode scheme: Product → Scheme → Edit Scheme → Run →
    /// Arguments → Environment Variables.
    ///
    /// If the env var is not set, logs a warning and returns without seeding.
    static func seedGoogleAPIKey() {
        guard let key = ProcessInfo.processInfo.environment["MUNIN_GOOGLE_API_KEY"] else {
            print("[DevConfig] ⚠️ MUNIN_GOOGLE_API_KEY not set in Xcode scheme — skipping API key seed. Set it in Product → Scheme → Edit Scheme → Run → Environment Variables.")
            return
        }

        do {
            try Secrets.save(
                key: ProviderType.google.keychainKey,
                value: key
            )
            print("[DevConfig] ✅ Seeded Google API key into Keychain")
        } catch {
            print("[DevConfig] ⚠️ Failed to seed Google API key: \(error)")
        }
    }

    #endif
}
