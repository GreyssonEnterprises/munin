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

// MARK: - Memory + Decay

extension Memory {
    /// Computes the effective relevance of this memory, factoring in temporal decay.
    ///
    /// Formula:
    /// ```
    /// importance × e^(−λ × daysSinceAccess) × log2(accessCount + 1) × typeWeight
    /// ```
    ///
    /// Vault memories bypass decay entirely and return their raw `importance` value.
    ///
    /// - Parameter config: Decay parameters. Defaults to `DecayConfig.default`.
    /// - Returns: A relevance score in `[0, ∞)`. Higher is more relevant.
    func effectiveRelevance(config: DecayConfig = .default) -> Double {
        // Vault memories are immune to decay.
        guard !isVault else { return importance }

        let now = Date().timeIntervalSince1970
        let daysSinceAccess = max(0, (now - Double(lastAccessed)) / 86_400.0)

        let decayFactor  = exp(-config.lambda * daysSinceAccess)
        let accessBoost  = log2(Double(accessCount + 1))
        let typeWeight   = config.typeWeights[type] ?? 1.0

        return importance * decayFactor * accessBoost * typeWeight
    }
}
