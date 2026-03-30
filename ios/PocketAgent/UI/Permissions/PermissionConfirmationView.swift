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

/// Modal sheet asking the user to approve or deny a tool's request for device access.
struct PermissionConfirmationView: View {
    let capability: DeviceCapability
    let approvalCount: Int
    let threshold: Int
    let onAllow: () -> Void
    let onDeny: () -> Void
    let onAlwaysAllow: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: capability.systemImage)
                .font(.system(size: 40))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)

            Text("Allow \(capability.displayName)?")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            Text(capability.explanation)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                Button("Deny") { onDeny() }
                    .buttonStyle(.bordered)
                    .accessibilityHint("Denies access to \(capability.displayName) for this request")

                Button("Allow This Time") { onAllow() }
                    .buttonStyle(.borderedProminent)
                    .accessibilityHint("Allows access to \(capability.displayName) once")
            }

            if approvalCount >= threshold {
                Button("Always Allow") { onAlwaysAllow() }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHint("Always allows access to \(capability.displayName) without asking again")
            }
        }
        .padding(24)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(radius: 10)
        .padding(.horizontal, 40)
    }
}

// MARK: - Preview

#Preview {
    ZStack {
        Color.gray.opacity(0.3).ignoresSafeArea()
        PermissionConfirmationView(
            capability: .calendar,
            approvalCount: 3,
            threshold: 3,
            onAllow: {},
            onDeny: {},
            onAlwaysAllow: {}
        )
    }
}
