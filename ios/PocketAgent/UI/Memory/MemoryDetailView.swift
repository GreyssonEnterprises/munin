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

// MARK: - MemoryDetailView

/// Full detail view for a single memory with content editing and vault controls.
struct MemoryDetailView: View {

    @State private var memory: Memory
    private let memoryStore: MemoryStore

    @State private var isEditing: Bool = false
    @State private var editedContent: String = ""
    @State private var editedImportance: Double = 0.5
    @State private var showDeleteAlert: Bool = false

    @Environment(\.dismiss) private var dismiss

    init(memory: Memory, memoryStore: MemoryStore) {
        _memory = State(initialValue: memory)
        self.memoryStore = memoryStore
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                contentSection
                detailsSection
                vaultSection

                if memory.sourceConversationId != nil {
                    sourceSection
                }
            }
            .padding()
        }
        .navigationTitle("Memory")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .alert("Delete Memory", isPresented: $showDeleteAlert) {
            Button("Delete", role: .destructive) { deleteMemory() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This memory will be permanently removed.")
        }
    }

    // MARK: - Content Section

    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Content")

            if isEditing {
                TextEditor(text: $editedContent)
                    .font(.body)
                    .frame(minHeight: 100)
                    .padding(8)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                Text(memory.content)
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    // MARK: - Details Section

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Details")

            VStack(spacing: 0) {
                DetailRow(label: "Type") {
                    Label(memory.type.displayName, systemImage: memory.type.systemImage)
                        .font(.caption)
                        .fontWeight(.medium)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(memory.type.color.opacity(0.15))
                        .foregroundStyle(memory.type.color)
                        .clipShape(Capsule())
                }

                Divider().padding(.leading)

                DetailRow(label: "Created") {
                    Text(memory.createdDate, style: .date)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Divider().padding(.leading)

                DetailRow(label: "Last accessed") {
                    Text(memory.lastAccessedDate, style: .relative)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Divider().padding(.leading)

                DetailRow(label: "Access count") {
                    Text("\(memory.accessCount)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Divider().padding(.leading)

                if isEditing {
                    importanceSlider
                } else {
                    importanceDisplay
                }
            }
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private var importanceSlider: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Importance")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                Spacer()
                Text("\(Int(editedImportance * 100))%")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: $editedImportance, in: 0...1, step: 0.05)
                .tint(importanceColor(editedImportance))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
    }

    private var importanceDisplay: some View {
        DetailRow(label: "Importance") {
            HStack(spacing: 8) {
                Text("\(Int(memory.importance * 100))%")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                ProgressView(value: memory.importance)
                    .tint(importanceColor(memory.importance))
                    .frame(width: 60)
            }
        }
    }

    // MARK: - Vault Section

    private var vaultSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Vault")

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Label("Vault memory", systemImage: "lock.fill")
                        .font(.subheadline)
                        .foregroundStyle(memory.isVault ? .yellow : .primary)
                    Spacer()
                    Toggle("Vault memory", isOn: Binding(
                        get: { memory.isVault },
                        set: { newValue in Task { await toggleVault(newValue) } }
                    ))
                    .labelsHidden()
                    .tint(.yellow)
                    .accessibilityLabel("Vault memory")
                    .accessibilityHint("Vault memories are never forgotten and always included in context")
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 12)

                Divider().padding(.leading)

                Text("Vault memories are never forgotten and always included in context.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    // MARK: - Source Section

    @ViewBuilder
    private var sourceSection: some View {
        if let conversationId = memory.sourceConversationId {
            VStack(alignment: .leading, spacing: 8) {
                sectionHeader("Source")

                HStack {
                    Label("Source conversation", systemImage: "bubble.left.and.bubble.right")
                        .font(.subheadline)
                    Spacer()
                    Text(String(conversationId.prefix(8)) + "…")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .monospaced()
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if isEditing {
            ToolbarItem(placement: .topBarLeading) {
                Button("Cancel") {
                    isEditing = false
                    editedContent = ""
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Save") {
                    Task { await saveMemory() }
                }
                .fontWeight(.semibold)
            }
        } else {
            ToolbarItem(placement: .topBarLeading) {
                Button(role: .destructive) {
                    showDeleteAlert = true
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(.red)
                }
                .accessibilityLabel("Delete memory")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") {
                    editedContent = memory.content
                    editedImportance = memory.importance
                    isEditing = true
                }
            }
        }
    }

    // MARK: - Actions

    private func saveMemory() async {
        var updated = memory
        updated.content = editedContent
        updated.importance = editedImportance
        do {
            try await memoryStore.update(updated)
            memory = updated
            isEditing = false
            Log.ui.debug("MemoryDetailView: saved memory \(memory.id, privacy: .public)")
        } catch {
            Log.ui.error("MemoryDetailView.saveMemory: \(error)")
        }
    }

    private func toggleVault(_ isVault: Bool) async {
        do {
            try await memoryStore.setVault(memory.id, isVault: isVault)
            memory.isVault = isVault
            Log.ui.debug("MemoryDetailView: vault=\(isVault, privacy: .public) for \(memory.id, privacy: .public)")
        } catch {
            Log.ui.error("MemoryDetailView.toggleVault: \(error)")
        }
    }

    private func deleteMemory() {
        Task {
            do {
                try await memoryStore.delete(memory.id)
                Log.ui.debug("MemoryDetailView: deleted memory \(memory.id, privacy: .public)")
                dismiss()
            } catch {
                Log.ui.error("MemoryDetailView.deleteMemory: \(error)")
            }
        }
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption)
            .fontWeight(.semibold)
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .tracking(0.5)
            .accessibilityAddTraits(.isHeader)
    }

    private func importanceColor(_ value: Double) -> Color {
        switch value {
        case 0.75...: return .green
        case 0.5..<0.75: return .orange
        default: return .gray
        }
    }
}

// MARK: - DetailRow

/// A horizontal label-value row used in the details section.
private struct DetailRow<Content: View>: View {

    let label: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.primary)
            Spacer()
            content()
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
    }
}

// MARK: - Preview

#Preview {
    if let db = try? AppDatabase.inMemory() {
        NavigationStack {
            MemoryDetailView(
                memory: Memory(
                    type: .personal,
                    content: "User prefers dark mode and large font sizes for better readability across all applications.",
                    sourceConversationId: "conv-abc-123-def-456",
                    importance: 0.85,
                    isVault: true
                ),
                memoryStore: MemoryStore(dbQueue: db.dbQueue)
            )
        }
    }
}
