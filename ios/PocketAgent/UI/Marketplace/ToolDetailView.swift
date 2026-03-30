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

// MARK: - ToolDetailView

/// Full detail view for a marketplace tool with install/uninstall actions.
struct ToolDetailView: View {

    let entry: CatalogEntry
    let isInstalled: Bool
    let userRating: Int?
    let onInstall: () async throws -> Void
    let onUninstall: () async throws -> Void
    let onRate: (Int) async -> Void

    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerSection
                descriptionSection
                permissionsSection
                ratingSection
                tagsSection
                metadataSection
            }
            .padding()
        }
        .navigationTitle(displayName)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Error", isPresented: .init(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var displayName: String {
        entry.manifest.name.replacingOccurrences(of: "_", with: " ").capitalized
    }

    // MARK: - Header

    @ViewBuilder
    private var headerSection: some View {
        HStack(spacing: 16) {
            // Icon
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.accentColor.gradient)
                    .frame(width: 64, height: 64)
                Text(entry.manifest.name.prefix(2).uppercased())
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(displayName)
                    .font(.title2.bold())
                if let author = entry.manifest.author {
                    Text("by \(author.name)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text("Version \(entry.manifest.version)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }

        // Install/Uninstall button
        Button {
            Task {
                isLoading = true
                defer { isLoading = false }
                do {
                    if isInstalled {
                        try await onUninstall()
                    } else {
                        try await onInstall()
                    }
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        } label: {
            HStack {
                if isLoading {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: isInstalled ? "trash" : "arrow.down.circle")
                    Text(isInstalled ? "Uninstall" : "Install")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        .buttonStyle(.borderedProminent)
        .tint(isInstalled ? .red : .accentColor)
        .disabled(isLoading)
    }

    // MARK: - Description

    @ViewBuilder
    private var descriptionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("About")
                .font(.headline)
            Text(entry.manifest.description)
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Permissions

    @ViewBuilder
    private var permissionsSection: some View {
        if let permissions = entry.manifest.permissions, !permissions.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Permissions Required")
                    .font(.headline)
                FlowLayout(spacing: 6) {
                    ForEach(permissions, id: \.self) { permission in
                        PermissionBadge(permission: permission)
                    }
                }
            }
        }
    }

    // MARK: - Rating

    @ViewBuilder
    private var ratingSection: some View {
        if isInstalled {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Rating")
                    .font(.headline)
                RatingView(
                    rating: userRating,
                    isEditable: true,
                    onRate: { rating in Task { await onRate(rating) } },
                    size: 28
                )
            }
        }
    }

    // MARK: - Tags

    @ViewBuilder
    private var tagsSection: some View {
        if let tags = entry.manifest.tags, !tags.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Tags")
                    .font(.headline)
                FlowLayout(spacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        Text(tag)
                            .font(.caption)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.blue.opacity(0.1), in: Capsule())
                            .foregroundStyle(.blue)
                    }
                }
            }
        }
    }

    // MARK: - Metadata

    @ViewBuilder
    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Details")
                .font(.headline)

            if let license = entry.manifest.license {
                MetadataRow(label: "License", value: license)
            }
            if let category = entry.category {
                MetadataRow(label: "Category", value: category.displayName)
            }
            if let installs = entry.installCount {
                MetadataRow(label: "Installs", value: "\(installs)")
            }
            if entry.manifest.sandbox?.effectiveNetwork == true {
                MetadataRow(label: "Network Access", value: "Required")
            }
        }
    }
}

// MARK: - MetadataRow

private struct MetadataRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
        }
        .font(.subheadline)
    }
}

// MARK: - FlowLayout

/// A simple flow layout that wraps items to the next line.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrange(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: proposal, subviews: subviews)
        for (index, offset) in result.offsets.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + offset.x, y: bounds.minY + offset.y),
                proposal: .unspecified
            )
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (offsets: [CGPoint], size: CGSize) {
        let maxWidth = proposal.width ?? .infinity
        var offsets: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var maxX: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > maxWidth, currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            offsets.append(CGPoint(x: currentX, y: currentY))
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            maxX = max(maxX, currentX)
        }

        return (offsets, CGSize(width: maxX, height: currentY + lineHeight))
    }
}
