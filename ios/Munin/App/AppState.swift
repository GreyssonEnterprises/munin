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

import Foundation
import Observation
import UIKit

/// Shared application state that drives navigation and UI updates across the app.
///
/// Access this from any SwiftUI view via `@Environment(AppState.self)`.
/// All mutations should occur on the main actor (SwiftUI views guarantee this).
@Observable @MainActor
final class AppState {

    // MARK: - Navigation State

    /// The conversation currently open in ChatView. `nil` when no conversation is selected.
    var selectedConversationId: String?

    // MARK: - Streaming State

    /// `true` while an LLM response is actively streaming into the current conversation.
    var isStreaming: Bool = false

    // MARK: - Provider State

    /// The provider configured and selected for making LLM requests.
    var activeProvider: Provider?

    // MARK: - Agent Loop

    /// The active agent loop wired to the current provider. Rebuilt whenever the provider changes.
    var agentLoop: AgentLoop?

    // MARK: - Error State

    /// A transient error message to display in an alert; set to `nil` to dismiss.
    var errorMessage: String?

    // MARK: - Stores

    /// Async CRUD access to the conversations table.
    let conversationStore: ConversationStore

    /// Async CRUD access to the messages table.
    let messageStore: MessageStore

    /// Async CRUD access to the providers table.
    let providerStore: ProviderStore

    /// Async CRUD access to the provider_health table.
    let providerHealthStore: ProviderHealthStore

    /// Thread-safe health tracker for LLM providers. Wraps ``providerHealthStore``
    /// with fire-and-forget recording so health tracking never blocks LLM requests.
    let healthTracker: ProviderHealthTracker

    /// Async CRUD access to the scheduled_tasks table.
    let scheduledTaskStore: ScheduledTaskStore

    /// Async CRUD access to the permissions table.
    let permissionStore: PermissionStore

    /// Async CRUD access to the audit_log table.
    let auditStore: AuditStore

    // MARK: - Phase 3 Stores

    /// Async CRUD access to the memories table.
    let memoryStore: MemoryStore

    /// Async CRUD access to the knowledge graph tables.
    let knowledgeGraphStore: KnowledgeGraphStore

    /// Async CRUD access to the conversation_summaries table.
    let summaryStore: SummaryStore

    // MARK: - Managers

    /// Manages scheduled task execution.
    let scheduleManager: ScheduleManager

    /// Manages device capability permissions and audit logging.
    var permissionManager: PermissionManager?

    // MARK: - Camera

    /// In-memory cache for processed images (used by CameraTool).
    let imageStore: ImageStore

    /// Bridges CameraTool requests to SwiftUI camera/picker sheets.
    @MainActor let cameraUIBridge: CameraUIBridge

    // MARK: - Voice

    /// Manages voice input sessions. Drives mic button state in MessageInput.
    @MainActor let voiceSessionManager: VoiceSessionManager

    /// Shared speech synthesizer for TTS (used by hands-free mode).
    @MainActor let speechSynthesizer: any SpeechSynthesizerProtocol

    /// Manages the continuous hands-free conversation session.
    @MainActor var handsFreeSessionManager: HandsFreeSessionManager?

    // MARK: - Onboarding

    /// Whether the user has completed the first-launch onboarding flow.
    var hasCompletedOnboarding: Bool {
        get { UserDefaults.standard.bool(forKey: OnboardingViewModel.onboardingKey) }
        set { UserDefaults.standard.set(newValue, forKey: OnboardingViewModel.onboardingKey) }
    }

    // MARK: - Personality

    /// Async CRUD access to the personality_profile table.
    var personalityProfileStore: PersonalityProfileStore?

    /// The current system prompt, assembled from the personality profile.
    /// Updated whenever `loadActiveProvider()` or `refreshActiveProvider()` runs.
    var currentSystemPrompt: String = "You are Munin, a helpful AI assistant on the user's phone. Be concise and helpful. Respect the user's time."

    // MARK: - Phase 5: Spending Guard

    /// Records per-turn API usage and enforces configurable spend limits.
    var usageStore: UsageStore?

    /// Evaluates whether a request is allowed given daily/weekly/monthly limits.
    var spendingGuard: SpendingGuard?

    // MARK: - Phase 5: Network

    /// Publishes real-time network connectivity state.
    var networkMonitor: NetworkMonitor?

    /// Queues outgoing messages when offline and replays them when connectivity returns.
    var offlineQueue: OfflineQueue?

    /// `true` when the device has no usable network path.
    /// Observed by `OfflineIndicatorView` in ChatView.
    var isOffline: Bool = false

    /// Cache for tool results, used as a fallback when the device is offline.
    var toolResultCache: ToolResultCache?

    // MARK: - Content Reports

    /// Content report store, created once and shared via dependency injection.
    /// Views should access this via AppState rather than `ContentReportStore.shared`.
    var contentReportStore: ContentReportStore? = ContentReportStore.shared

    // MARK: - Storage Abstraction

    /// Manages the active knowledge storage provider and provider migrations.
    var knowledgeStorageManager: KnowledgeStorageManager?

    // MARK: - Phase 7: Marketplace

    /// Manages marketplace tool catalog, installation, and runtime registration.
    var marketplaceManager: MarketplaceManager?

    /// Per-tool sandboxed key-value storage for marketplace tools.
    var toolStorage: ToolStorage?

    /// Store for installed marketplace tools metadata.
    var installedToolStore: InstalledToolStore?

    // MARK: - Coordinators

    /// Manages agent loop lifecycle, tool registration, and product-layer injection points.
    let agentCoordinator: AgentCoordinator

    /// Manages LLM provider loading, network monitoring, and offline queue replay.
    var networkCoordinator: NetworkCoordinator?

    // MARK: - Sync

    /// Manages CloudKit synchronization. `nil` when sync is not configured.
    var cloudSyncManager: CloudSyncManager?

    // MARK: - Error State

    /// A recoverable application-level error to display to the user. Set to `nil` to dismiss.
    var currentError: AppError?

    // MARK: - Phase 5: Conversation Cost

    /// The accumulated estimated cost for the currently selected conversation.
    var currentConversationCost: Double = 0

    // MARK: - Init

    init(
        conversationStore: ConversationStore,
        messageStore: MessageStore,
        providerStore: ProviderStore,
        providerHealthStore: ProviderHealthStore,
        scheduledTaskStore: ScheduledTaskStore,
        permissionStore: PermissionStore,
        auditStore: AuditStore,
        memoryStore: MemoryStore,
        knowledgeGraphStore: KnowledgeGraphStore,
        summaryStore: SummaryStore
    ) {
        self.conversationStore = conversationStore
        self.messageStore = messageStore
        self.providerStore = providerStore
        self.providerHealthStore = providerHealthStore
        self.healthTracker = ProviderHealthTracker(healthStore: providerHealthStore)
        self.scheduledTaskStore = scheduledTaskStore
        self.permissionStore = permissionStore
        self.auditStore = auditStore
        self.memoryStore = memoryStore
        self.knowledgeGraphStore = knowledgeGraphStore
        self.summaryStore = summaryStore
        self.agentCoordinator = AgentCoordinator()
        self.scheduleManager = ScheduleManager(store: scheduledTaskStore)
        self.permissionManager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        self.imageStore = ImageStore()
        self.cameraUIBridge = MainActor.assumeIsolated { CameraUIBridge() }
        self.voiceSessionManager = MainActor.assumeIsolated {
            VoiceSessionManager(recognizer: LiveSpeechRecognizer())
        }
        self.speechSynthesizer = MainActor.assumeIsolated {
            LiveSpeechSynthesizer() as any SpeechSynthesizerProtocol
        }
    }

    // MARK: - Provider Loading

    /// Loads all providers from the database, sets `activeProvider`, and rebuilds `agentLoop`.
    func loadActiveProvider() async {
        do {
            let providers = try await providerStore.fetchAll()
            activeProvider = providers.first
            // Use the default system prompt. Product-layer PersonalityPromptBuilder
            // can override currentSystemPrompt when available.
            agentLoop = await buildAgentLoop()
            buildHandsFreeSessionManager()
        } catch {
            errorMessage = "Failed to load providers: \(error.localizedDescription)"
        }
    }

    /// Refreshes `activeProvider` and `agentLoop` from the database after a save or delete.
    func refreshActiveProvider() async {
        await loadActiveProvider()
    }

    // MARK: - Agent Loop Factory

    /// Constructs an ``AgentLoop`` wired to the current active provider.
    ///
    /// Delegates to ``AgentCoordinator/buildAgentLoop(for:using:)`` which registers
    /// all Phase 1-3 tools, attaches the memory retriever, and wires post-conversation
    /// hooks. Product-layer features (enhanced memory, personality learning,
    /// crystallization) are injected via ``agentCoordinator`` before this is called.
    ///
    /// - Returns: A fully configured ``AgentLoop``, or `nil` when no provider is
    ///   configured or its API key cannot be loaded from the Keychain.
    func buildAgentLoop() async -> AgentLoop? {
        guard let provider = activeProvider else { return nil }

        let deps = AgentLoopDependencies(
            conversationStore: conversationStore,
            messageStore: messageStore,
            memoryStore: memoryStore,
            permissionManager: permissionManager,
            imageStore: imageStore,
            cameraUIBridge: cameraUIBridge,
            spendingGuard: spendingGuard,
            installedToolStore: installedToolStore,
            toolStorage: toolStorage
        )

        let result = await agentCoordinator.buildAgentLoop(for: provider, using: deps)
        if let mm = result.marketplaceManager {
            self.marketplaceManager = mm
        }
        return result.agentLoop
    }

    // MARK: - Hands-Free Session

    /// Builds or rebuilds the ``HandsFreeSessionManager`` wired to the current agent loop.
    func buildHandsFreeSessionManager() {
        guard let loop = agentLoop else { return }

        let recognizer = LiveSpeechRecognizer()
        let synthesizer = self.speechSynthesizer
        let wakeWordDetector = LiveWakeWordDetector()
        let audioCoordinator = AudioSessionCoordinator()

        handsFreeSessionManager = HandsFreeSessionManager(
            recognizer: recognizer,
            synthesizer: synthesizer,
            wakeWordDetector: wakeWordDetector,
            audioCoordinator: audioCoordinator,
            onTranscriptionReady: { [weak self] transcription in
                guard let self else { return "" }
                let (conversationId, config) = await MainActor.run {
                    let cid: String
                    if let existing = self.selectedConversationId {
                        cid = existing
                    } else {
                        let newId = UUID().uuidString
                        self.selectedConversationId = newId
                        cid = newId
                    }
                    let cfg = LLMRequestConfig(
                        model: self.activeProvider?.defaultModel,
                        systemPrompt: self.currentSystemPrompt
                    )
                    return (cid, cfg)
                }

                let stream = await loop.sendMessage(
                    transcription,
                    conversationId: conversationId,
                    config: config
                )

                var fullResponse = ""
                do {
                    for try await chunk in stream {
                        switch chunk {
                        case .text(let text):
                            fullResponse += text
                        case .error(let error):
                            throw error
                        default:
                            break
                        }
                    }
                } catch {
                    return "Sorry, I had trouble processing that. \(error.localizedDescription)"
                }

                return fullResponse
            }
        )
    }

    // MARK: - Schedule Manager

    /// Starts the schedule manager. Called once at app launch.
    func startScheduleManager() {
        Task {
            await scheduleManager.start()
        }
    }

    // MARK: - Network Monitor

    /// Starts the network monitor and begins propagating connectivity state.
    ///
    /// Delegates to ``NetworkCoordinator/startNetworkMonitor(onConnectivityChange:)``
    /// for event-driven updates instead of timer-based polling. Called once at app launch.
    func startNetworkMonitor() {
        networkCoordinator?.startNetworkMonitor { [weak self] connected in
            self?.isOffline = !connected
        }
    }

    // MARK: - Offline Queue Replay

    /// Attempts to send all queued messages now that connectivity has been
    /// restored. Should be called when `isOffline` transitions from `true` to
    /// `false`.
    func replayOfflineQueue(conversationId: String) {
        guard let loop = agentLoop else { return }
        let config = LLMRequestConfig(
            model: activeProvider?.defaultModel,
            systemPrompt: currentSystemPrompt
        )
        networkCoordinator?.replayOfflineQueue(
            conversationId: conversationId,
            agentLoop: loop,
            config: config
        )
    }
}
