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
import os

// MARK: - DeleteAllCount

/// Aggregate counts used by the "delete all" confirmation flow.
struct DeleteAllCount {
    var conversations: Int = 0
    var memories: Int = 0
    var entities: Int = 0

    static let zero = DeleteAllCount()
}

// MARK: - DeleteConversationsView

/// Multi-select list for deleting individual conversations.
struct DeleteConversationsView: View {

    @Environment(AppState.self) private var appState
    let onDeleted: (Int) -> Void

    @State private var conversations: [Conversation] = []
    @State private var selected: Set<String> = []
    @State private var isLoading = true
    @State private var showConfirm = false

    var body: some View {
        List(conversations, id: \.id, selection: $selected) { conv in
            VStack(alignment: .leading, spacing: 2) {
                Text(conv.title ?? "Untitled")
                    .font(.body)
                Text(conv.updatedDate.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Select Conversations")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Delete (\(selected.count))", role: .destructive) {
                    showConfirm = true
                }
                .disabled(selected.isEmpty)
            }
        }
        .alert("Delete \(selected.count) \(selected.count == 1 ? "Conversation" : "Conversations")?",
               isPresented: $showConfirm) {
            Button("Delete", role: .destructive) { Task { await deleteSelected() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Messages will be permanently removed. This cannot be undone.")
        }
        .task { await load() }
        .overlay {
            if isLoading {
                ProgressView()
            } else if conversations.isEmpty {
                ContentUnavailableView("No Conversations", systemImage: "bubble.left.and.bubble.right")
            }
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            conversations = try await appState.conversationStore.fetchAll()
        } catch {
            Log.ui.error("DeleteConversationsView.load: \(error)")
        }
    }

    private func deleteSelected() async {
        let ids = selected
        var count = 0
        for id in ids {
            do {
                if try await appState.conversationStore.delete(id) { count += 1 }
            } catch {
                Log.ui.error("DeleteConversationsView: failed to delete \(id, privacy: .public): \(error)")
            }
        }
        selected.removeAll()
        await load()
        if count > 0 { onDeleted(count) }
    }
}

// MARK: - DeleteMemoriesView

/// Multi-select list for deleting individual memories.
struct DeleteMemoriesView: View {

    @Environment(AppState.self) private var appState
    let onDeleted: (Int) -> Void

    @State private var memories: [Memory] = []
    @State private var selected: Set<String> = []
    @State private var isLoading = true
    @State private var showConfirm = false

    var body: some View {
        List(memories, id: \.id, selection: $selected) { memory in
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    if memory.isVault {
                        Image(systemName: "lock.fill")
                            .foregroundStyle(.yellow)
                            .font(.caption)
                    }
                    Text(memory.type.rawValue.capitalized)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(memory.content)
                    .font(.body)
                    .lineLimit(2)
                Text(memory.createdDate.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 2)
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Select Memories")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Delete (\(selected.count))", role: .destructive) {
                    showConfirm = true
                }
                .disabled(selected.isEmpty)
            }
        }
        .alert("Delete \(selected.count) \(selected.count == 1 ? "Memory" : "Memories")?",
               isPresented: $showConfirm) {
            Button("Delete", role: .destructive) { Task { await deleteSelected() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("These memories will be permanently removed. Vault memories are protected and cannot be deleted here.")
        }
        .task { await load() }
        .overlay {
            if isLoading {
                ProgressView()
            } else if memories.isEmpty {
                ContentUnavailableView("No Memories", systemImage: "brain")
            }
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            memories = try await appState.memoryStore.fetchAll()
        } catch {
            Log.ui.error("DeleteMemoriesView.load: \(error)")
        }
    }

    private func deleteSelected() async {
        // Vault memories are protected — silently skip them.
        let ids = selected
        var count = 0
        for id in ids {
            if let mem = memories.first(where: { $0.id == id }), mem.isVault { continue }
            do {
                if try await appState.memoryStore.delete(id) { count += 1 }
            } catch {
                Log.ui.error("DeleteMemoriesView: failed to delete \(id, privacy: .public): \(error)")
            }
        }
        selected.removeAll()
        await load()
        if count > 0 { onDeleted(count) }
    }
}

// MARK: - BannerView

/// A transient success/error banner shown at the top of the privacy settings.
struct BannerView: View {
    let message: String
    let isError: Bool
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? .red : .green)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.primary)
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
    }
}

// MARK: - ShareSheet

/// UIViewControllerRepresentable wrapper for UIActivityViewController.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
