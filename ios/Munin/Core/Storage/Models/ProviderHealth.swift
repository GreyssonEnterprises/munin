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

// MARK: - ProviderHealthStatus

/// Computed health status for a provider.
enum ProviderHealthStatus: String, Sendable {
    /// Provider is operating normally.
    case healthy
    /// Provider is degraded — success rate is below the warning threshold.
    case degraded
    /// Provider is considered down — success rate is below the failure threshold.
    case unhealthy
}

// MARK: - ProviderHealthConfig

/// Thresholds and timing configuration for provider health tracking.
struct ProviderHealthConfig: Sendable {
    /// Success-rate below this value triggers `.degraded` status (0–1 scale).
    var degradedThreshold: Double
    /// Success-rate below this value triggers `.unhealthy` status (0–1 scale).
    var unhealthyThreshold: Double
    /// Maximum latency in milliseconds before a request is considered timed out.
    var timeoutMs: Double
    /// Minimum number of requests required before status can be degraded or unhealthy.
    var minSampleSize: Int

    /// Default production thresholds.
    static let `default` = ProviderHealthConfig(
        degradedThreshold: 0.8,
        unhealthyThreshold: 0.5,
        timeoutMs: 30_000,
        minSampleSize: 3
    )
}

// MARK: - ProviderHealth

/// Tracks success/failure statistics for a provider to compute health scores.
struct ProviderHealth: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "provider_health"

    var providerId: String
    var lastChecked: Int64
    var successCount: Int
    var failureCount: Int

    init(
        providerId: String,
        lastChecked: Int64 = Int64(Date().timeIntervalSince1970),
        successCount: Int = 0,
        failureCount: Int = 0
    ) {
        self.providerId = providerId
        self.lastChecked = lastChecked
        self.successCount = successCount
        self.failureCount = failureCount
    }

    /// Health score from 0.0 (dead) to 1.0 (perfect).
    var healthScore: Double {
        let total = successCount + failureCount
        guard total > 0 else { return 1.0 } // Unknown = healthy
        return Double(successCount) / Double(total)
    }

    /// Computes the health status based on the given configuration thresholds.
    func status(config: ProviderHealthConfig) -> ProviderHealthStatus {
        let total = successCount + failureCount
        guard total >= config.minSampleSize else { return .healthy }
        if healthScore < config.unhealthyThreshold { return .unhealthy }
        if healthScore < config.degradedThreshold { return .degraded }
        return .healthy
    }

    enum CodingKeys: String, CodingKey {
        case providerId = "provider_id"
        case lastChecked = "last_checked"
        case successCount = "success_count"
        case failureCount = "failure_count"
    }
}
