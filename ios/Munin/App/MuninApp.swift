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

@main
struct MuninApp: App {

    private let appDatabase: AppDatabase
    private let appState: AppState

    init() {
        #if DEBUG
        DevConfig.seedGoogleAPIKey()
        #endif

        do {
            let path = try AppDatabase.defaultDatabasePath()
            let db = try AppDatabase(path: path)
            appDatabase = db
            let state = AppState(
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
            )
            // Personality
            state.personalityProfileStore = PersonalityProfileStore(dbQueue: db.dbQueue)
            // Phase 5: Spending Guard
            let usageStore = UsageStore(dbQueue: db.dbQueue)
            state.usageStore = usageStore
            state.spendingGuard = SpendingGuard(usageStore: usageStore)
            // Phase 5: Network monitoring + offline queue + tool result cache
            let netMonitor = NetworkMonitor()
            let offQueue = OfflineQueue()
            state.networkMonitor = netMonitor
            state.offlineQueue = offQueue
            state.toolResultCache = ToolResultCache()
            state.networkCoordinator = NetworkCoordinator(
                providerStore: state.providerStore,
                networkMonitor: netMonitor,
                offlineQueue: offQueue
            )
            // Phase 7: Marketplace stores
            let installedToolStore = InstalledToolStore(dbQueue: db.dbQueue)
            state.installedToolStore = installedToolStore
            if let toolStorage = try? ToolStorage(dbQueue: db.dbQueue) {
                state.toolStorage = toolStorage
            }
            appState = state
        } catch {
            fatalError("Failed to initialise database: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(appState)
                .task {
                    await appState.loadActiveProvider()
                    appState.startScheduleManager()
                    appState.startNetworkMonitor()
                }
                .alert("Error", isPresented: Binding(
                    get: { appState.errorMessage != nil },
                    set: { if !$0 { appState.errorMessage = nil } }
                )) {
                    Button("OK") { appState.errorMessage = nil }
                } message: {
                    Text(appState.errorMessage ?? "")
                }
                .fullScreenCover(isPresented: Binding(
                    get: { !appState.hasCompletedOnboarding },
                    set: { _ in }
                )) {
                    OnboardingView(
                        viewModel: OnboardingViewModel(
                            providerStore: appState.providerStore,
                            personalityProfileStore: appState.personalityProfileStore
                        ) { @MainActor in
                            appState.hasCompletedOnboarding = true
                            Task { await appState.loadActiveProvider() }
                        }
                    )
                }
        }
    }
}

// MARK: - RootTabView

/// Top-level tab bar providing access to Chats, Memories, and Settings.
private struct RootTabView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        TabView {
            ConversationListView()
                .tabItem {
                    Label("Chats", systemImage: "message.fill")
                }

            NavigationStack {
                MemoryListView(memoryStore: appState.memoryStore)
            }
            .tabItem {
                Label("Memories", systemImage: "brain.fill")
            }

            if let manager = appState.marketplaceManager {
                MarketplaceView(manager: manager)
                    .tabItem {
                        Label("Tools", systemImage: "puzzlepiece.extension.fill")
                    }
            }

            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label("Settings", systemImage: "gearshape.fill")
            }
        }
    }
}
