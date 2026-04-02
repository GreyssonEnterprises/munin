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

// MARK: - ToolCardView

/// A card displaying a tool's summary in the marketplace grid/list.
struct ToolCardView: View {

    let entry: CatalogEntry
    let isInstalled: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header: icon + name + version
            HStack(spacing: 12) {
                toolIcon
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.manifest.name.replacingOccurrences(of: "_", with: " ").capitalized)
                        .font(.headline)
                        .lineLimit(1)
                    Text("v\(entry.manifest.version)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isInstalled {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .accessibilityLabel("Installed")
                }
            }

            // Description
            Text(entry.manifest.description)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            // Footer: rating + category
            HStack {
                if let rating = entry.rating {
                    CatalogRatingView(rating: rating, count: entry.ratingCount)
                }
                Spacer()
                if let category = entry.category {
                    Text(category.displayName)
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(.fill.tertiary, in: Capsule())
                }
            }

            // Tags
            if let tags = entry.manifest.tags, !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(tags.prefix(4), id: \.self) { tag in
                            Text(tag)
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.blue.opacity(0.1), in: Capsule())
                                .foregroundStyle(.blue)
                        }
                    }
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(entry.manifest.name.replacingOccurrences(of: "_", with: " ")), \(entry.manifest.description)")
    }

    // MARK: - Tool Icon

    @ViewBuilder
    private var toolIcon: some View {
        let initials = entry.manifest.name.prefix(2).uppercased()
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(iconColor.gradient)
                .frame(width: 44, height: 44)
            Text(initials)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
    }

    private var iconColor: Color {
        switch entry.category {
        case .productivity:   return .blue
        case .utilities:      return .orange
        case .developer:      return .purple
        case .fun:            return .pink
        case .education:      return .green
        case .finance:        return .mint
        case .health:         return .red
        case .communication:  return .indigo
        case .none:           return .gray
        }
    }
}
