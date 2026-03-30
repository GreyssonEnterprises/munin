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

// MARK: - MarketplaceView

/// Main marketplace browse view with search, category filtering, and tool cards.
struct MarketplaceView: View {

    let manager: MarketplaceManager

    @State private var searchText = ""
    @State private var selectedCategory: ToolCategory?
    @State private var catalog: [CatalogEntry] = []
    @State private var installedNames: Set<String> = []
    @State private var installedTools: [InstalledTool] = []
    @State private var selectedEntry: CatalogEntry?
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading marketplace...")
                } else if filteredTools.isEmpty {
                    emptyState
                } else {
                    toolList
                }
            }
            .navigationTitle("Tool Marketplace")
            .searchable(text: $searchText, prompt: "Search tools...")
            .task { await loadData() }
            .refreshable { await loadData() }
            .sheet(item: $selectedEntry) { entry in
                NavigationStack {
                    toolDetail(for: entry)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { selectedEntry = nil }
                            }
                        }
                }
            }
        }
    }

    // MARK: - Filtered Tools

    private var filteredTools: [CatalogEntry] {
        var results = catalog

        if let category = selectedCategory {
            results = results.filter { $0.category == category }
        }

        if !searchText.isEmpty {
            let query = searchText.lowercased()
            results = results.filter { entry in
                entry.manifest.name.lowercased().contains(query) ||
                entry.manifest.description.lowercased().contains(query) ||
                (entry.manifest.tags ?? []).contains { $0.lowercased().contains(query) }
            }
        }

        return results
    }

    // MARK: - Tool List

    @ViewBuilder
    private var toolList: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                CategoryFilter(selected: $selectedCategory)
                    .padding(.bottom, 4)

                ForEach(filteredTools) { entry in
                    Button {
                        selectedEntry = entry
                    } label: {
                        ToolCardView(
                            entry: entry,
                            isInstalled: installedNames.contains(entry.manifest.name)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            .padding(.bottom)
        }
    }

    // MARK: - Empty State

    @ViewBuilder
    private var emptyState: some View {
        ContentUnavailableView {
            Label("No Tools Found", systemImage: "magnifyingglass")
        } description: {
            if searchText.isEmpty {
                Text("No tools available in this category.")
            } else {
                Text("No tools match \"\(searchText)\".")
            }
        }
    }

    // MARK: - Tool Detail

    @ViewBuilder
    private func toolDetail(for entry: CatalogEntry) -> some View {
        let installed = installedTools.first(where: { $0.name == entry.manifest.name })

        ToolDetailView(
            entry: entry,
            isInstalled: installed != nil,
            userRating: installed?.userRating,
            onInstall: {
                try await manager.install(name: entry.manifest.name)
                await loadData()
            },
            onUninstall: {
                try await manager.uninstall(name: entry.manifest.name)
                await loadData()
                selectedEntry = nil
            },
            onRate: { rating in
                Task {
                    try? await manager.rate(name: entry.manifest.name, rating: rating)
                    await loadData()
                }
            }
        )
    }

    // MARK: - Data Loading

    private func loadData() async {
        await manager.loadCatalog()
        await manager.loadInstalledTools()
        catalog = await manager.catalog
        let tools = await manager.installedTools
        installedTools = tools
        installedNames = Set(tools.map(\.name))
        isLoading = false
    }
}
