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

// MARK: - MemorySortOrder

/// Sort options for the memory list.
private enum MemorySortOrder: String, CaseIterable {
    case importance  = "Importance"
    case dateCreated = "Date Created"
    case lastAccessed = "Last Accessed"
    case type        = "Type"
}

// MARK: - MemoryListView

/// Displays all stored memories with search, type filtering, vault toggle, and sort controls.
struct MemoryListView: View {

    private let memoryStore: MemoryStore

    @State private var memories: [Memory] = []
    @State private var searchText: String = ""
    @State private var selectedType: MemoryType? = nil     // nil = all types
    @State private var showVaultOnly: Bool = false
    @State private var sortOrder: MemorySortOrder = .importance

    init(memoryStore: MemoryStore) {
        self.memoryStore = memoryStore
    }

    var body: some View {
        NavigationStack {
            List {
                filterSection

                if filteredMemories.isEmpty {
                    emptyState
                } else {
                    ForEach(filteredMemories, id: \.id) { memory in
                        NavigationLink {
                            MemoryDetailView(memory: memory, memoryStore: memoryStore)
                        } label: {
                            MemoryRowView(memory: memory)
                        }
                    }
                    .onDelete(perform: deleteMemories)
                }
            }
            .navigationTitle("Memories")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $searchText, prompt: "Search memories")
            .toolbar { toolbarContent }
            .task { await loadMemories() }
            .refreshable { await loadMemories() }
        }
    }

    // MARK: - Filter Section

    @ViewBuilder
    private var filterSection: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    TypeFilterChip(label: "All", color: .accentColor, isSelected: selectedType == nil) {
                        selectedType = nil
                    }

                    ForEach(MemoryType.allCases, id: \.self) { type in
                        TypeFilterChip(
                            label: type.displayName,
                            color: type.color,
                            isSelected: selectedType == type
                        ) {
                            selectedType = (selectedType == type) ? nil : type
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Toggle("Vault Only", isOn: $showVaultOnly)
                .toggleStyle(.switch)
                .tint(.yellow)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "brain")
                .font(.system(size: 44))
                .foregroundStyle(.tertiary)

            Text(searchText.isEmpty ? "No memories yet" : "No matching memories")
                .font(.headline)
                .foregroundStyle(.secondary)

            Text(
                searchText.isEmpty
                    ? "Memories are extracted automatically from your conversations."
                    : "Try adjusting your search or filters."
            )
            .font(.subheadline)
            .foregroundStyle(.tertiary)
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .listRowBackground(Color.clear)
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Picker("Sort by", selection: $sortOrder) {
                    ForEach(MemorySortOrder.allCases, id: \.self) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .accessibilityLabel("Sort memories")
                    .accessibilityHint("Currently sorted by \(sortOrder.rawValue.lowercased())")
            }
        }
    }

    // MARK: - Filtered & Sorted Memories

    private var filteredMemories: [Memory] {
        var result = memories

        if let type = selectedType {
            result = result.filter { $0.type == type }
        }

        if showVaultOnly {
            result = result.filter { $0.isVault }
        }

        if !searchText.isEmpty {
            let query = searchText.lowercased()
            result = result.filter { $0.content.lowercased().contains(query) }
        }

        switch sortOrder {
        case .importance:
            result.sort { $0.importance > $1.importance }
        case .dateCreated:
            result.sort { $0.createdAt > $1.createdAt }
        case .lastAccessed:
            result.sort { $0.lastAccessed > $1.lastAccessed }
        case .type:
            result.sort { $0.type.rawValue < $1.type.rawValue }
        }

        return result
    }

    // MARK: - Data

    private func loadMemories() async {
        do {
            memories = try await memoryStore.fetchAll()
            Log.ui.debug("MemoryListView: loaded \(memories.count) memories")
        } catch {
            Log.ui.error("MemoryListView.loadMemories: \(error)")
        }
    }

    private func deleteMemories(at offsets: IndexSet) {
        let idsToDelete = offsets.map { filteredMemories[$0].id }
        Task {
            for id in idsToDelete {
                do {
                    try await memoryStore.delete(id)
                    Log.ui.debug("MemoryListView: deleted memory \(id, privacy: .public)")
                } catch {
                    Log.ui.error("MemoryListView.deleteMemories: \(error)")
                }
            }
            await loadMemories()
        }
    }
}

// MARK: - TypeFilterChip

/// A pill-shaped filter toggle for memory type selection.
private struct TypeFilterChip: View {

    let label: String
    let color: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.caption)
                .fontWeight(isSelected ? .semibold : .regular)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? color : color.opacity(0.12))
                .foregroundStyle(isSelected ? .white : color)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isSelected ? "\(label), selected" : label)
        .accessibilityHint(isSelected ? "Tap to show all memory types" : "Tap to filter by \(label) memories")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Preview

#Preview {
    if let db = try? AppDatabase.inMemory() {
        MemoryListView(memoryStore: MemoryStore(dbQueue: db.dbQueue))
    }
}
