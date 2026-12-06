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

// MARK: - ProviderHealthTracker

/// Fire-and-forget wrapper around ``ProviderHealthStore`` so LLM request paths
/// can record success/failure without awaiting storage I/O.
final class ProviderHealthTracker: Sendable {
    private let healthStore: ProviderHealthStore

    init(healthStore: ProviderHealthStore) {
        self.healthStore = healthStore
    }

    /// Records a provider attempt without blocking the caller.
    func recordAttempt(providerId: String, success: Bool) {
        Task {
            do {
                try await healthStore.recordAttempt(providerId: providerId, success: success)
            } catch {
                Log.network.error(
                    "ProviderHealthTracker.recordAttempt failed for \(providerId, privacy: .public): \(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }
}
