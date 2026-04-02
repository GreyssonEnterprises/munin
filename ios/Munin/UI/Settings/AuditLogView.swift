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

/// Displays the last 30 days of permission audit log entries.
struct AuditLogView: View {
    @Environment(AppState.self) private var appState
    @State private var entries: [AuditEntry] = []

    var body: some View {
        List {
            if entries.isEmpty {
                Text("No activity logged yet.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(entries, id: \.id) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(entry.capability.capitalized)
                                .font(.caption)
                                .fontWeight(.medium)
                            Spacer()
                            Text(entry.action)
                                .font(.caption)
                                .foregroundStyle(entry.action == "allowed" ? .green : .red)
                        }
                        Text("Tool: \(entry.toolName)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if let detail = entry.detail {
                            Text(detail)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        Text(Date(timeIntervalSince1970: TimeInterval(entry.createdAt)), style: .relative)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(entry.capability.capitalized) \(entry.action) by \(entry.toolName)")
                }
            }
        }
        .navigationTitle("Activity Log")
        .task { await loadEntries() }
    }

    // MARK: - Private

    private func loadEntries() async {
        let now = Int64(Date().timeIntervalSince1970)
        let thirtyDaysAgo = now - (30 * 86400)
        entries = (try? await appState.auditStore.fetchRange(from: thirtyDaysAgo, to: now)) ?? []
    }
}

// MARK: - Preview

#Preview {
    if let db = try? AppDatabase.inMemory() {
        NavigationStack {
            AuditLogView()
                .environment(AppState(
                    conversationStore: ConversationStore(dbQueue: db.dbQueue),
                    messageStore: MessageStore(dbQueue: db.dbQueue),
                    providerStore: ProviderStore(dbQueue: db.dbQueue),
                    providerHealthStore: ProviderHealthStore(dbQueue: db.dbQueue),
                    scheduledTaskStore: ScheduledTaskStore(dbQueue: db.dbQueue),
                    permissionStore: PermissionStore(dbQueue: db.dbQueue),
                    auditStore: AuditStore(dbQueue: db.dbQueue),
                    memoryStore: MemoryStore(dbQueue: db.dbQueue),
                    knowledgeGraphStore: KnowledgeGraphStore(dbQueue: db.dbQueue),
                    summaryStore: SummaryStore(dbQueue: db.dbQueue)
                ))
        }
    }
}
