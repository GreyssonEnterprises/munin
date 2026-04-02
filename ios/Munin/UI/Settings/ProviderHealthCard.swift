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

import SwiftUI

// MARK: - ProviderHealthCard

/// Compact status indicator showing a provider's health as a green/yellow/red dot with details.
struct ProviderHealthCard: View {
    let health: ProviderHealth?

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor)
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)

            if health != nil {
                Text(statusLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(healthAccessibilityLabel)
    }

    private var healthStatus: ProviderHealthStatus {
        health?.status(config: .default) ?? .healthy
    }

    private var statusLabel: String {
        guard let health else { return "" }
        switch healthStatus {
        case .healthy:   return "\(Int(health.healthScore * 100))%"
        case .degraded:  return "Degraded"
        case .unhealthy: return "Down"
        }
    }

    private var healthAccessibilityLabel: String {
        guard let health else { return "Health unknown" }
        switch healthStatus {
        case .healthy:   return "Provider healthy, \(Int(health.healthScore * 100)) percent"
        case .degraded:  return "Provider degraded, \(Int(health.healthScore * 100)) percent success rate"
        case .unhealthy: return "Provider unhealthy"
        }
    }

    private var statusColor: Color {
        switch healthStatus {
        case .healthy:   return .green
        case .degraded:  return .yellow
        case .unhealthy: return .red
        }
    }
}
