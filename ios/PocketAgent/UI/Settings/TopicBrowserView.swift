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

/// Displays crystallized topic documents in a browsable list.
/// Each topic can be tapped to view its full Markdown content.
struct TopicBrowserView: View {

    @Environment(AppState.self) private var appState

    @State private var topics: [CrystalizedTopic] = []
    @State private var isLoading = false
    @State private var searchText = ""

    var body: some View {
        List {
            if isLoading && topics.isEmpty {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Loading topics…")
                        .foregroundStyle(.secondary)
                }
            } else if filteredTopics.isEmpty {
                ContentUnavailableView(
                    "No Topics",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text(searchText.isEmpty
                        ? "Topics will appear here after crystallization runs."
                        : "No topics match your search."
                    )
                )
            } else {
                ForEach(filteredTopics, id: \.id) { topic in
                    NavigationLink {
                        TopicDetailView(topic: topic)
                    } label: {
                        TopicRow(topic: topic)
                    }
                }
                .onDelete(perform: deleteTopics)
            }
        }
        .navigationTitle("Knowledge Topics")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search topics")
        .task { await loadTopics() }
        .refreshable { await loadTopics() }
    }

    // MARK: - Computed

    private var filteredTopics: [CrystalizedTopic] {
        guard !searchText.isEmpty else { return topics }
        let query = searchText.lowercased()
        return topics.filter {
            $0.title.lowercased().contains(query) ||
            $0.content.lowercased().contains(query)
        }
    }

    // MARK: - Data

    private func loadTopics() async {
        guard let manager = appState.knowledgeStorageManager else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            topics = try await manager.listAll()
        } catch {
            Log.ui.error("TopicBrowserView.loadTopics: \(error)")
            appState.currentError = .storage(.readFailed(entity: "topics", reason: error.localizedDescription))
        }
    }

    private func deleteTopics(at offsets: IndexSet) {
        guard let manager = appState.knowledgeStorageManager else { return }
        let toDelete = offsets.map { filteredTopics[$0] }
        Task {
            for topic in toDelete {
                do {
                    try await manager.delete(id: topic.id)
                } catch {
                    Log.ui.error("TopicBrowserView.deleteTopic: \(error)")
                }
            }
            await loadTopics()
        }
    }
}

// MARK: - TopicRow

private struct TopicRow: View {
    let topic: CrystalizedTopic

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(topic.title)
                .font(.headline)
                .lineLimit(1)

            HStack(spacing: 12) {
                Label("\(topic.relatedMemoryIds.count) memories", systemImage: "brain.head.profile")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Label("v\(topic.version)", systemImage: "clock.arrow.circlepath")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text(topic.lastSynthesizedDate, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityLabel("\(topic.title), version \(topic.version), \(topic.relatedMemoryIds.count) memories")
    }
}

// MARK: - TopicDetailView

/// Shows the full Markdown content of a crystallized topic.
private struct TopicDetailView: View {
    let topic: CrystalizedTopic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Header
                VStack(alignment: .leading, spacing: 4) {
                    Text(topic.title)
                        .font(.title2)
                        .bold()

                    HStack(spacing: 12) {
                        Label("Version \(topic.version)", systemImage: "clock.arrow.circlepath")
                        Label("\(topic.relatedMemoryIds.count) memories", systemImage: "brain.head.profile")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Text("Last synthesized: \(topic.lastSynthesizedDate, style: .date)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Divider()

                // Content
                Text(topic.content)
                    .font(.body)
                    .textSelection(.enabled)
            }
            .padding()
        }
        .navigationTitle(topic.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
