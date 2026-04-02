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

// MARK: - PermissionBadge

/// A small badge showing a device permission requirement.
struct PermissionBadge: View {

    let permission: ToolPermission

    var body: some View {
        Label {
            Text(permission.displayName)
                .font(.caption)
        } icon: {
            Image(systemName: permission.iconName)
                .font(.caption)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.fill.tertiary, in: Capsule())
        .accessibilityLabel("Requires \(permission.displayName)")
    }
}

// MARK: - ToolPermission Display

extension ToolPermission {

    /// Human-readable name for display.
    var displayName: String {
        switch self {
        case .location:     return "Location"
        case .contacts:     return "Contacts"
        case .calendar:     return "Calendar"
        case .reminders:    return "Reminders"
        case .camera:       return "Camera"
        case .photoLibrary: return "Photo Library"
        case .microphone:   return "Microphone"
        case .network:      return "Network"
        }
    }

    /// SF Symbol icon name.
    var iconName: String {
        switch self {
        case .location:     return "location.fill"
        case .contacts:     return "person.crop.circle.fill"
        case .calendar:     return "calendar"
        case .reminders:    return "checklist"
        case .camera:       return "camera.fill"
        case .photoLibrary: return "photo.fill"
        case .microphone:   return "mic.fill"
        case .network:      return "network"
        }
    }
}
