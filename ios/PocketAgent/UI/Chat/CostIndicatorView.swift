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

// MARK: - CostIndicatorView

/// A subtle badge in ChatView that shows the accumulated API cost for the current conversation.
///
/// Shown as a small pill in the toolbar. Tapping it navigates to `SpendingSettingsView`.
/// Displays nothing if spending tracking is not configured.
struct CostIndicatorView: View {

    let cost: Double

    var body: some View {
        if cost > 0 {
            Text(formattedCost)
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill(Color(.secondarySystemBackground))
                )
                .accessibilityLabel("Conversation cost: \(formattedCost)")
                .accessibilityHint("Shows estimated API cost for this conversation")
        }
    }

    private var formattedCost: String {
        if cost < 0.001 {
            return String(format: "$%.6f", cost)
        } else if cost < 0.01 {
            return String(format: "$%.4f", cost)
        } else {
            return String(format: "$%.2f", cost)
        }
    }
}

// MARK: - Preview

#Preview {
    HStack(spacing: 12) {
        CostIndicatorView(cost: 0.000142)
        CostIndicatorView(cost: 0.0034)
        CostIndicatorView(cost: 0.123)
        CostIndicatorView(cost: 0)
    }
    .padding()
}
