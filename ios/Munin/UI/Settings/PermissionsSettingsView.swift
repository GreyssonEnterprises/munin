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

/// Settings screen where users configure in-app permission preferences for each capability.
struct PermissionsSettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var records: [DeviceCapability: PermissionRecord] = [:]

    var body: some View {
        List {
            ForEach(DeviceCapability.allCases, id: \.self) { capability in
                HStack {
                    Image(systemName: capability.systemImage)
                        .frame(width: 24)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading) {
                        Text(capability.displayName)
                        Text(capability.explanation)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Picker(capability.displayName, selection: preferenceBinding(for: capability)) {
                        Text("Ask").tag(InAppPreference.askEachTime)
                        Text("Allow").tag(InAppPreference.alwaysAllow)
                        Text("Deny").tag(InAppPreference.alwaysDeny)
                    }
                    .pickerStyle(.menu)
                    .accessibilityLabel("\(capability.displayName) permission")
                    .accessibilityHint("Choose whether to ask each time, always allow, or always deny")
                }
            }
        }
        .navigationTitle("Permissions")
        .task { await loadRecords() }
    }

    // MARK: - Private

    private func preferenceBinding(for capability: DeviceCapability) -> Binding<InAppPreference> {
        Binding(
            get: { records[capability]?.inAppPreference ?? .askEachTime },
            set: { newValue in
                Task {
                    await appState.permissionManager?.setPreference(capability, preference: newValue)
                    await loadRecords()
                }
            }
        )
    }

    private func loadRecords() async {
        if let all = try? await appState.permissionStore.fetchAll() {
            var map: [DeviceCapability: PermissionRecord] = [:]
            for record in all {
                if let cap = DeviceCapability(rawValue: record.capability) {
                    map[cap] = record
                }
            }
            records = map
        }
    }
}

// MARK: - Preview

#Preview {
    if let db = try? AppDatabase.inMemory() {
        NavigationStack {
            PermissionsSettingsView()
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
