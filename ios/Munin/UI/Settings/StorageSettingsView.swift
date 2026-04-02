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

/// Settings screen for selecting the active knowledge storage provider.
///
/// Displays all available providers with their real-time availability badges,
/// a migration progress overlay while switching providers, and an error alert
/// on failure.
struct StorageSettingsView: View {

    @Environment(AppState.self) private var appState

    @State private var providerNames: [String] = []
    @State private var activeProviderName: String = ""
    @State private var availabilityMap: [String: Bool] = [:]
    @State private var isMigrating: Bool = false
    @State private var migrationError: String?
    @State private var showError: Bool = false

    var body: some View {
        List {
            Section {
                if isMigrating {
                    HStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Migrating data…")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Data migration in progress")
                } else {
                    ForEach(providerNames, id: \.self) { name in
                        providerRow(name: name)
                    }
                }
            } header: {
                Text("Storage Provider")
            } footer: {
                Text(
                    "Knowledge topics are stored with the selected provider. " +
                    "Switching providers migrates all existing data automatically."
                )
                .font(.caption)
            }
        }
        .navigationTitle("Knowledge Storage")
        .navigationBarTitleDisplayMode(.large)
        .task { await loadProviders() }
        .alert("Migration Failed", isPresented: $showError, presenting: migrationError) { _ in
            Button("OK", role: .cancel) {}
        } message: { errorText in
            Text(errorText)
        }
    }

    // MARK: - Provider Row

    @ViewBuilder
    private func providerRow(name: String) -> some View {
        let isActive = name == activeProviderName
        let isAvailable = availabilityMap[name] ?? false

        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(.headline)

                HStack(spacing: 4) {
                    Circle()
                        .fill(isAvailable ? Color.green : Color.secondary)
                        .frame(width: 8, height: 8)
                    Text(isAvailable ? "Available" : "Unavailable")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if isActive {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityLabel("Active provider")
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !isActive, isAvailable else { return }
            Task { await switchTo(name: name) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(name), \(isAvailable ? "available" : "unavailable")\(isActive ? ", active" : "")"
        )
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityHint(
            isActive ? "" : (isAvailable ? "Tap to switch to this provider" : "Provider unavailable")
        )
    }

    // MARK: - Data

    private func loadProviders() async {
        guard let mgr = appState.knowledgeStorageManager else { return }
        let providers = await mgr.availableProviders
        let active = await mgr.activeProvider
        let migrating = await mgr.isMigrating

        var availability: [String: Bool] = [:]
        for provider in providers {
            availability[provider.displayName] = await provider.isAvailable
        }

        providerNames = providers.map { $0.displayName }
        activeProviderName = active.displayName
        availabilityMap = availability
        isMigrating = migrating
    }

    private func switchTo(name: String) async {
        guard let mgr = appState.knowledgeStorageManager else { return }
        let providers = await mgr.availableProviders
        guard let target = providers.first(where: { $0.displayName == name }) else { return }

        isMigrating = true
        defer { isMigrating = false }

        do {
            try await mgr.switchProvider(to: target)
            activeProviderName = name
        } catch {
            migrationError = error.localizedDescription
            showError = true
        }
    }
}

// MARK: - Preview

#Preview {
    if let db = try? AppDatabase.inMemory() {
        NavigationStack {
            StorageSettingsView()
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
