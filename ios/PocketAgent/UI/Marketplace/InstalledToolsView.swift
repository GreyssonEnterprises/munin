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

// MARK: - InstalledToolsView

/// Settings section showing installed marketplace tools with enable/disable toggles.
struct InstalledToolsView: View {

    let manager: MarketplaceManager

    @State private var tools: [InstalledTool] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if tools.isEmpty {
                ContentUnavailableView {
                    Label("No Tools Installed", systemImage: "puzzlepiece.extension")
                } description: {
                    Text("Install tools from the marketplace to extend your agent's capabilities.")
                }
            } else {
                List {
                    ForEach(tools) { tool in
                        installedToolRow(tool)
                    }
                    .onDelete(perform: uninstallTools)
                }
            }
        }
        .navigationTitle("Installed Tools")
        .task { await loadTools() }
        .alert("Error", isPresented: .init(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Tool Row

    @ViewBuilder
    private func installedToolRow(_ tool: InstalledTool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(tool.name.replacingOccurrences(of: "_", with: " ").capitalized)
                    .font(.headline)
                Text("v\(tool.version)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let rating = tool.userRating {
                    RatingView(rating: rating, size: 12)
                }
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { tool.enabled },
                set: { newValue in
                    Task {
                        do {
                            try await manager.setEnabled(newValue, name: tool.name)
                            await loadTools()
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                }
            ))
            .labelsHidden()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(tool.name.replacingOccurrences(of: "_", with: " ")), version \(tool.version), \(tool.enabled ? "enabled" : "disabled")")
    }

    // MARK: - Actions

    private func uninstallTools(at offsets: IndexSet) {
        Task {
            for index in offsets {
                let tool = tools[index]
                do {
                    try await manager.uninstall(name: tool.name)
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            await loadTools()
        }
    }

    private func loadTools() async {
        await manager.loadInstalledTools()
        tools = await manager.installedTools
        isLoading = false
    }
}
