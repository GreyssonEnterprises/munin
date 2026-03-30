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

// MARK: - OfflineIndicatorView

/// A compact banner displayed in the chat toolbar when the device has no
/// network connectivity. Automatically hides when connectivity is restored.
struct OfflineIndicatorView: View {

    /// `true` when the device is offline (no network path available).
    let isOffline: Bool

    var body: some View {
        if isOffline {
            HStack(spacing: 6) {
                Image(systemName: "wifi.slash")
                    .font(.caption2.bold())
                Text("Offline", tableName: "Localizable")
                    .font(.caption.bold())
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.orange, in: Capsule())
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityLabel(Text("No internet connection", tableName: "Localizable"))
            .accessibilityAddTraits(.updatesFrequently)
        }
    }
}

// MARK: - Preview

#Preview {
    VStack(spacing: 20) {
        OfflineIndicatorView(isOffline: true)
        OfflineIndicatorView(isOffline: false)
    }
    .padding()
}
