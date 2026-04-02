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

/// Manages the agent loop lifecycle, tool registration, and post-conversation hooks.
///
/// The open-core agent loop works without enhanced memory, personality, or crystallization.
/// Those are product-layer features injected at runtime via optional protocols:
///
/// - ``memoryRetriever``: Defaults to ``SimpleMemoryRetriever``. Product layer replaces with
///   `DecayAwareMemoryRetriever` for embedding search and knowledge-graph context.
/// - ``postConversationHooks``: Empty by default. Product layer appends `FactExtractor`,
///   `KGExtractor`, `PersonalityLearner`, `Crystallization`, etc.
/// - ``llmProviderWrapper``: Identity by default. Product layer can wrap with
///   `HealthAwareLLMProvider` for latency/error tracking.
@MainActor
final class AgentCoordinator {

    // MARK: - Product-Layer Injection Points

    /// Memory retriever for injecting long-term memory into agent context.
    ///
    /// Defaults to `nil`. When `nil`, ``buildAgentLoop(for:using:)`` creates a
    /// ``SimpleMemoryRetriever`` from the provided ``MemoryStore``. Product layer can
    /// set this to a `DecayAwareMemoryRetriever` for richer recall.
    var memoryRetriever: (any MemoryRetriever)?

    /// Hooks that run after each conversation turn completes.
    ///
    /// Empty by default. Product layer appends fact extraction, knowledge-graph
    /// extraction, personality learning, and crystallization hooks.
    var postConversationHooks: [AgentLoop.PostConversationHook] = []

    /// Optional wrapper applied to the raw ``LLMProvider`` before it reaches the agent loop.
    ///
    /// Identity by default (`nil` means no wrapping). Product layer can set this to wrap
    /// with `HealthAwareLLMProvider` for latency tracking and error recording.
    var llmProviderWrapper: ((any LLMProvider) -> any LLMProvider)?

    // MARK: - Agent Loop Factory

    /// Constructs an ``AgentLoop`` and optionally a ``MarketplaceManager``.
    ///
    /// Registers all Phase 1-3 tools, attaches the memory retriever, and wires
    /// post-conversation hooks for fact extraction and knowledge-graph updates.
    ///
    /// - Parameters:
    ///   - provider: The configured ``Provider`` model from the database.
    ///   - deps: Shared dependencies from ``AppState`` needed to build the loop.
    /// - Returns: A tuple of the configured agent loop (or `nil` when the provider's
    ///   API key cannot be loaded from the Keychain) and an optional marketplace manager.
    func buildAgentLoop(
        for provider: Provider,
        using deps: AgentLoopDependencies
    ) async -> (agentLoop: AgentLoop?, marketplaceManager: MarketplaceManager?) {
        guard let providerType = ProviderType(rawValue: provider.type) else {
            return (nil, nil)
        }
        guard let key = try? Secrets.load(
            key: providerType.keychainKey,
            prompt: "Authenticate to access your \(providerType.displayName) API key"
        ) else {
            return (nil, nil)
        }

        let baseURL = provider.baseUrl.flatMap { URL(string: $0) } ?? providerType.defaultBaseURL
        let rawProvider: any LLMProvider
        switch providerType {
        case .openai:    rawProvider = OpenAIProvider(apiKey: key, baseURL: baseURL)
        case .anthropic: rawProvider = AnthropicProvider(apiKey: key, baseURL: baseURL)
        case .google:    rawProvider = GoogleProvider(apiKey: key, baseURL: baseURL)
        }

        // Apply product-layer wrapper if configured, otherwise use the raw provider.
        let llmProvider: any LLMProvider = llmProviderWrapper?(rawProvider) ?? rawProvider

        let registry = ToolRegistry()

        // Register Phase 1 tools.
        await registry.register(CalculatorTool())
        await registry.register(WebSearchTool())

        if let pm = deps.permissionManager {
            await registry.register(LocationTool(permissionManager: pm))
            await registry.register(ContactsTool(permissionManager: pm))
            await registry.register(RemindersTool(permissionManager: pm))
            await registry.register(CalendarTool(permissionManager: pm))
            await registry.register(CameraTool(
                permissionManager: pm,
                imageStore: deps.imageStore,
                uiBridge: deps.cameraUIBridge
            ))
        }

        // Phase 3: Memory tool.
        await registry.register(RememberTool(memoryStore: deps.memoryStore))

        // Phase 7: Marketplace tools - register installed tools from the catalog.
        let marketplaceManager = await registerMarketplaceTools(
            registry: registry,
            installedToolStore: deps.installedToolStore,
            toolStorage: deps.toolStorage
        )

        // Build memory retriever: use injected one, or fall back to SimpleMemoryRetriever.
        let retriever: any MemoryRetriever = memoryRetriever
            ?? SimpleMemoryRetriever(memoryStore: deps.memoryStore)

        // Build the content filter service.
        let contentFilterService = ContentFilterService()

        let loop = AgentLoop(
            provider: llmProvider,
            conversationStore: deps.conversationStore,
            messageStore: deps.messageStore,
            toolRegistry: registry,
            memoryRetriever: retriever,
            memoryFormatter: MemoryFormatter(),
            postConversationHooks: postConversationHooks,
            spendingGuard: deps.spendingGuard,
            contentFilter: contentFilterService
        )

        return (loop, marketplaceManager)
    }

    // MARK: - Marketplace Registration

    /// Registers installed marketplace tools into the provided ``ToolRegistry``.
    ///
    /// - Returns: The configured ``MarketplaceManager``, or `nil` if marketplace
    ///   stores are not available.
    private func registerMarketplaceTools(
        registry: ToolRegistry,
        installedToolStore: InstalledToolStore?,
        toolStorage: ToolStorage?
    ) async -> MarketplaceManager? {
        guard let toolStore = installedToolStore, let tStorage = toolStorage else {
            return nil
        }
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
        return mpManager
    }
}

// MARK: - AgentLoopDependencies

/// Shared dependencies passed from ``AppState`` into ``AgentCoordinator`` for building
/// the agent loop. Avoids coupling the coordinator to the full ``AppState``.
@MainActor
struct AgentLoopDependencies {
    let conversationStore: ConversationStore
    let messageStore: MessageStore
    let memoryStore: MemoryStore
    let permissionManager: PermissionManager?
    let imageStore: ImageStore
    let cameraUIBridge: CameraUIBridge
    let spendingGuard: SpendingGuard?
    let installedToolStore: InstalledToolStore?
    let toolStorage: ToolStorage?
}
