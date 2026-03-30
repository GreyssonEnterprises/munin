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

// MARK: - MemoryType UI Helpers

extension MemoryType {
    /// Human-readable display name for the type.
    var displayName: String {
        switch self {
        case .personal:     return "Personal"
        case .preference:   return "Preference"
        case .relationship: return "Relationship"
        case .event:        return "Event"
        case .procedure:    return "Procedure"
        case .commitment:   return "Commitment"
        case .technical:    return "Technical"
        case .general:      return "General"
        case .personality:  return "Personality"
        }
    }

    /// SF Symbol name representing this memory type.
    var systemImage: String {
        switch self {
        case .personal:     return "person.fill"
        case .preference:   return "slider.horizontal.3"
        case .relationship: return "person.2.fill"
        case .event:        return "calendar"
        case .procedure:    return "list.number"
        case .commitment:   return "checkmark.seal.fill"
        case .technical:    return "wrench.and.screwdriver.fill"
        case .general:      return "square.grid.2x2.fill"
        case .personality:  return "person.text.rectangle"
        }
    }

    /// Tint color for this memory type.
    var color: Color {
        switch self {
        case .personal:     return .blue
        case .preference:   return .purple
        case .relationship: return .green
        case .event:        return .orange
        case .procedure:    return .cyan
        case .commitment:   return .red
        case .technical:    return .indigo
        case .general:      return .gray
        case .personality:  return .pink
        }
    }
}

// MARK: - MemoryRowView

/// A single row in the memory list showing content preview, type badge, and vault indicator.
struct MemoryRowView: View {

    let memory: Memory

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(memory.content)
                    .font(.body)
                    .lineLimit(2)
                    .foregroundStyle(.primary)

                HStack(spacing: 8) {
                    // Type badge
                    Label(memory.type.displayName, systemImage: memory.type.systemImage)
                        .font(.caption2)
                        .fontWeight(.medium)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(memory.type.color.opacity(0.15))
                        .foregroundStyle(memory.type.color)
                        .clipShape(Capsule())

                    // Relative date
                    Text(memory.createdDate, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)

                    Spacer()

                    // Importance indicator
                    ImportanceBadge(importance: memory.importance)
                }
            }

            // Vault lock icon
            if memory.isVault {
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.yellow)
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 4)
        .accessibilityLabel(accessibilityLabel)
    }

    // MARK: - Private

    private var accessibilityLabel: String {
        var parts = [memory.type.displayName, memory.content]
        if memory.isVault { parts.append("Vault memory") }
        return parts.joined(separator: ", ")
    }
}

// MARK: - ImportanceBadge

/// Compact visual indicator showing a memory's importance percentage.
private struct ImportanceBadge: View {

    let importance: Double

    private var percentage: Int { Int(importance * 100) }

    private var color: Color {
        switch importance {
        case 0.75...: return .green
        case 0.5..<0.75: return .orange
        default: return .gray
        }
    }

    var body: some View {
        HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(color)
                .frame(width: 3, height: max(4, 12 * importance))
                .animation(.easeInOut(duration: 0.2), value: importance)

            Text("\(percentage)%")
                .font(.caption2)
                .foregroundStyle(color)
                .monospacedDigit()
        }
        .accessibilityLabel("Importance \(percentage) percent")
    }
}

// MARK: - Preview

#Preview {
    List {
        MemoryRowView(memory: Memory(
            type: .personal,
            content: "User prefers dark mode and large font sizes for better readability.",
            importance: 0.85,
            isVault: true
        ))
        MemoryRowView(memory: Memory(
            type: .preference,
            content: "Prefers concise responses without excessive explanation.",
            importance: 0.6
        ))
        MemoryRowView(memory: Memory(
            type: .technical,
            content: "Working on a Swift 6 iOS app using GRDB for local database storage.",
            importance: 0.35
        ))
    }
}
