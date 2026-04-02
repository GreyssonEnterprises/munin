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

// MARK: - DecayConfig

/// Configuration for the memory decay model.
///
/// Effective relevance is computed as:
/// ```
/// importance × e^(−λ × daysSinceAccess) × log2(accessCount + 1) × typeWeight
/// ```
/// Vault memories bypass decay entirely.
struct DecayConfig: Sendable {
    /// Decay-rate constant λ. Default 0.03 gives an approximate 23-day half-life.
    let lambda: Double

    /// Per-type relevance multipliers.
    let typeWeights: [MemoryType: Double]

    /// Canonical default configuration (λ=0.03, standard type weights).
    static let `default` = DecayConfig(lambda: 0.03)

    /// The canonical default type weights used for merging.
    private static let defaultTypeWeights: [MemoryType: Double] = [
        .personal:     1.0,
        .preference:   1.2,
        .relationship: 1.1,
        .event:        1.0,
        .procedure:    1.0,
        .commitment:   1.1,
        .technical:    1.0,
        .general:      1.0,
        .personality:  1.2
    ]

    /// Creates a `DecayConfig`, merging any provided `typeWeights` over the defaults.
    init(lambda: Double = 0.03, typeWeights: [MemoryType: Double] = [:]) {
        self.lambda = lambda
        if typeWeights.isEmpty {
            self.typeWeights = DecayConfig.defaultTypeWeights
        } else {
            var merged = DecayConfig.defaultTypeWeights
            for (key, value) in typeWeights {
                merged[key] = value
            }
            self.typeWeights = merged
        }
    }
}
