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

    // MARK: - Crystallization

    /// Orchestrates semantic crystallization of accumulated memories into topic documents.
    /// `nil` when the feature is disabled.
    var crystallizationService: CrystallizationService?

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
            // Rebuild the personality-aware system prompt before building the agent loop.
            if let profileStore = personalityProfileStore {
                let builder = PersonalityPromptBuilder(
                    profileStore: profileStore,
                    memoryStore: memoryStore
                )
                currentSystemPrompt = await builder.build()
            }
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
    /// Registers all Phase 1–3 tools, attaches the memory retriever, and wires
    /// post-conversation hooks for fact extraction and knowledge-graph updates.
    ///
    /// - Returns: A fully configured ``AgentLoop``, or `nil` when no provider is
    ///   configured or its API key cannot be loaded from the Keychain.
    func buildAgentLoop() async -> AgentLoop? {
        guard let provider = activeProvider else { return nil }
        guard let providerType = ProviderType(rawValue: provider.type) else { return nil }
        guard let key = try? Secrets.load(
            key: providerType.keychainKey,
            prompt: "Authenticate to access your \(providerType.displayName) API key"
        ) else { return nil }

        let baseURL = provider.baseUrl.flatMap { URL(string: $0) } ?? providerType.defaultBaseURL
        let rawProvider: any LLMProvider
        switch providerType {
        case .openai:    rawProvider = OpenAIProvider(apiKey: key, baseURL: baseURL)
        case .anthropic: rawProvider = AnthropicProvider(apiKey: key, baseURL: baseURL)
        case .google:    rawProvider = GoogleProvider(apiKey: key, baseURL: baseURL)
        }

        // Wrap in health-aware decorator for latency/error tracking and automatic fallback.
        let llmProvider: any LLMProvider = HealthAwareLLMProvider(
            primary: rawProvider,
            primaryId: provider.id,
            healthTracker: healthTracker
        )

        let registry = ToolRegistry()
        let permMgr = self.permissionManager
        let imgStore = self.imageStore
        let camBridge = self.cameraUIBridge
        let memStore = self.memoryStore
        let graphStore = self.knowledgeGraphStore

        // Register tools before constructing AgentLoop so all tools are available on first request.
        await registry.register(CalculatorTool())
        await registry.register(WebSearchTool())

        if let pm = permMgr {
            await registry.register(LocationTool(permissionManager: pm))
            await registry.register(ContactsTool(permissionManager: pm))
            await registry.register(RemindersTool(permissionManager: pm))
            await registry.register(CalendarTool(permissionManager: pm))
            await registry.register(CameraTool(
                permissionManager: pm,
                imageStore: imgStore,
                uiBridge: camBridge
            ))
        }

        await registry.register(RememberTool(memoryStore: memStore))

        // Phase 7: Marketplace tools — register installed tools from the catalog.
        if let toolStore = self.installedToolStore, let tStorage = self.toolStorage {
            let bundledProviders: [String: any ToolProvider] = [
                "unit_converter": UnitConverterTool(),
                "random_number": RandomNumberTool(),
                "text_transform": TextTransformTool(),
            ]
            let mpManager = MarketplaceManager(
                store: toolStore,
                toolStorage: tStorage,
                toolRegistry: registry,
                bundledProviders: bundledProviders
            )
            await mpManager.loadInstalledTools()
            self.marketplaceManager = mpManager
        }

        // Phase 3: Shared entity name cache for knowledge graph lookups.
        let entityNameCache = EntityNameCache()

        // Phase 3: Memory retriever with optional semantic search.
        let retriever = DecayAwareMemoryRetriever(
            memoryStore: memStore,
            graphStore: graphStore,
            entityNameCache: entityNameCache
        )

        // Phase 3: Post-conversation hooks for fact and graph extraction.
        let factExtractor = FactExtractor(memoryStore: memStore)
        let graphExtractor = KnowledgeGraphExtractor(
            graphStore: graphStore,
            memoryStore: memStore,
            entityNameCache: entityNameCache
        )

        // Personality: learner hook.
        let profileStore = self.personalityProfileStore
        let personalityLearner: PersonalityLearner? = profileStore.map {
            PersonalityLearner(memoryStore: memStore, profileStore: $0, spendingGuard: spendingGuard)
        }

        var hooks: [AgentLoop.PostConversationHook] = [
            { messages, conversationId, provider, config in
                await factExtractor.extractFromConversation(
                    messages: messages,
                    conversationId: conversationId,
                    provider: provider,
                    requestConfig: config
                )
            },
            { messages, conversationId, _, _ in
                // Convert Message objects to (role, content) tuples for the rule-based extractor.
                let tuples = messages.compactMap { msg -> (role: String, content: String)? in
                    guard let content = msg.content else { return nil }
                    return (role: msg.role.rawValue, content: content)
                }
                _ = try? await graphExtractor.extract(
                    from: tuples,
                    conversationId: conversationId,
                    sourceMemoryId: nil
                )
            }
        ]

        if let learner = personalityLearner {
            hooks.append { messages, conversationId, provider, config in
                await learner.analyzeSession(
                    conversationId: conversationId,
                    messages: messages,
                    provider: provider,
                    config: config
                )
            }
        }

        // Crystallization: record each conversation so the auto-threshold can trigger.
        let crystalService = self.crystallizationService
        if let cs = crystalService {
            hooks.append { _, _, _, _ in
                await cs.recordNewMemory()
            }
        }

        // Build the content filter service (provider safety + local keyword filter).
        let contentFilterService = ContentFilterService()

        return AgentLoop(
            provider: llmProvider,
            conversationStore: conversationStore,
            messageStore: messageStore,
            toolRegistry: registry,
            memoryRetriever: retriever,
            memoryFormatter: MemoryFormatter(),
            postConversationHooks: hooks,
            spendingGuard: spendingGuard,
            contentFilter: contentFilterService
        )
    }

    // MARK: - Crystallization

    /// Enables semantic crystallization with the current provider and storage manager.
    func enableCrystallization() async {
        guard let provider = activeProvider,
              let providerType = ProviderType(rawValue: provider.type),
              let key = try? Secrets.load(
                  key: providerType.keychainKey,
                  prompt: "Authenticate to access your \(providerType.displayName) API key"
              ),
              let storageManager = knowledgeStorageManager
        else { return }

        let baseURL = provider.baseUrl.flatMap { URL(string: $0) } ?? providerType.defaultBaseURL
        let llmProvider: any LLMProvider
        switch providerType {
        case .openai:    llmProvider = OpenAIProvider(apiKey: key, baseURL: baseURL)
        case .anthropic: llmProvider = AnthropicProvider(apiKey: key, baseURL: baseURL)
        case .google:    llmProvider = GoogleProvider(apiKey: key, baseURL: baseURL)
        }

        var config = CrystallizationConfig.load()
        config.isEnabled = true
        config.save()

        crystallizationService = CrystallizationService(
            memoryStore: memoryStore,
            graphStore: knowledgeGraphStore,
            storageManager: storageManager,
            engine: LLMCrystallizationEngine(provider: llmProvider),
            config: config
        )

        // Rebuild agent loop to include the crystallization hook.
        agentLoop = await buildAgentLoop()
    }

    /// Disables semantic crystallization.
    func disableCrystallization() async {
        crystallizationService = nil
        var config = CrystallizationConfig.load()
        config.isEnabled = false
        config.save()

        // Rebuild agent loop to remove the crystallization hook.
        agentLoop = await buildAgentLoop()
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
    /// Uses `NetworkMonitor.connectivityStream()` for event-driven updates
    /// instead of timer-based polling. Called once at app launch.
    func startNetworkMonitor() {
        guard let monitor = networkMonitor else { return }
        Task { [weak self] in
            await monitor.start()
            // React to connectivity changes via AsyncStream (no polling).
            for await connected in monitor.connectivityStream() {
                await MainActor.run { [weak self] in
                    self?.isOffline = !connected
                }
            }
        }
    }

    // MARK: - Offline Queue Replay

    /// Attempts to send all queued messages now that connectivity has been
    /// restored. Should be called when `isOffline` transitions from `true` to
    /// `false`.
    func replayOfflineQueue(conversationId: String) {
        guard let queue = offlineQueue, let loop = agentLoop else { return }
        Task { @MainActor in
            while let message = await queue.dequeue() {
                let config = LLMRequestConfig(
                    model: activeProvider?.defaultModel,
                    systemPrompt: currentSystemPrompt
                )
                let stream = await loop.sendMessage(
                    message.text,
                    conversationId: conversationId,
                    config: config
                )
                do {
                    for try await chunk in stream {
                        if case .error(let e) = chunk { throw e }
                    }
                } catch {
                    // Re-enqueue on failure so it isn't lost.
                    await queue.enqueue(message)
                    break
                }
            }
        }
    }
}
