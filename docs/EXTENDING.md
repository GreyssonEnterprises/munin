# Munin Extension Point Architecture

> How the proprietary product layer (or any fork) hooks into the Munin framework.

Munin is designed as an open-core framework. The framework provides working primitives; a product layer replaces or decorates them with tuned implementations. This document maps every extension point, the protocol to implement, and where to wire it in.

---

## Table of Contents

1. [Memory Retrieval](#memory-retrieval)
2. [Post-Conversation Processing](#post-conversation-processing)
3. [Provider Enhancement](#provider-enhancement)
4. [System Prompt Customization](#system-prompt-customization)
5. [Model Routing](#model-routing)
6. [Tool Marketplace](#tool-marketplace)
7. [Content Filtering](#content-filtering)
8. [Voice Pipeline](#voice-pipeline)
9. [Knowledge Storage](#knowledge-storage)

---

## Memory Retrieval

**Protocol:** `MemoryRetriever` (`ios/Munin/Core/Agent/MemoryRetriever.swift`)

The open-core ships `SimpleMemoryRetriever`, which does keyword matching against `MemoryStore`. A product layer replaces this with a richer implementation (embedding search, decay scoring, knowledge graph context).

### Protocol Definition

```swift
protocol MemoryRetriever: Sendable {
    func retrieve(
        query: String,
        limit: Int,
        minRelevance: Double,
        includeVault: Bool,
        includeGraphContext: Bool
    ) async throws -> [MemoryResult]
}
```

Each `MemoryResult` carries a `Memory`, a `relevance` score, and optional `graphContext` (a string of related knowledge graph relationships to inject alongside the memory).

### Example: Embedding-Based Retriever

```swift
final class EmbeddingMemoryRetriever: MemoryRetriever {
    private let memoryStore: MemoryStore
    private let graphStore: KnowledgeGraphStore
    private let embedder: SentenceEmbedder  // your embedding model

    func retrieve(
        query: String,
        limit: Int,
        minRelevance: Double,
        includeVault: Bool,
        includeGraphContext: Bool
    ) async throws -> [MemoryResult] {
        let queryEmbedding = try await embedder.embed(query)
        var results = try await memoryStore.fetchBySimilarity(
            embedding: queryEmbedding,
            limit: limit,
            minScore: minRelevance
        )

        if includeGraphContext {
            results = try await attachGraphContext(to: results)
        }

        if includeVault {
            let vault = try await memoryStore.fetchVaultMemories()
            results.append(contentsOf: vault.map {
                MemoryResult(memory: $0, relevance: 1.0)
            })
        }

        return results.sorted { $0.relevance > $1.relevance }
    }
}
```

### Wiring

Inject your retriever when building the agent loop in `AppState.buildAgentLoop()`:

```swift
let agentLoop = AgentLoop(
    provider: provider,
    conversationStore: conversationStore,
    messageStore: messageStore,
    memoryRetriever: EmbeddingMemoryRetriever(
        memoryStore: memoryStore,
        graphStore: graphStore,
        embedder: embedder
    ),
    memoryFormatter: memoryFormatter
)
```

---

## Post-Conversation Processing

**Type:** `AgentLoop.PostConversationHook`

The agent loop accepts an array of hooks that run after each conversation turn. These are the primary extension point for background intelligence gathering.

### Hook Signature

```swift
typealias PostConversationHook = @Sendable (
    _ messages: [Message],
    _ conversationId: String,
    _ provider: any LLMProvider,
    _ config: LLMRequestConfig
) async -> Void
```

### Use Cases

| Hook | Purpose |
|------|---------|
| Fact extraction | Parse the conversation for new facts to persist in `MemoryStore` |
| Knowledge graph extraction | Identify entities and relationships, persist in `KnowledgeGraphStore` |
| Personality learning | Update `PersonalityProfile` based on user preferences |
| Crystallization | Consolidate related memories into `CrystalizedTopic` summaries |
| Conversation summary | Generate a rolling summary via `ConversationSummarizer` |

### Example: Fact Extraction Hook

```swift
let factExtractionHook: AgentLoop.PostConversationHook = { messages, conversationId, provider, config in
    let extractionPrompt = """
    Extract any new facts, preferences, or commitments from this conversation.
    Return JSON: [{"type": "fact"|"preference"|"event", "content": "..."}]
    """

    let extractionConfig = LLMRequestConfig(
        model: config.model,
        maxTokens: 1024,
        temperature: 0.3,
        systemPrompt: extractionPrompt
    )

    let stream = provider.sendMessage(
        messages: messages,
        tools: [],
        config: extractionConfig
    )

    var response = ""
    for try await chunk in stream {
        if case .text(let text) = chunk { response += text }
    }

    // Parse and persist extracted facts to MemoryStore...
}
```

### Wiring

Pass hooks during `AgentLoop` construction:

```swift
let agentLoop = AgentLoop(
    provider: provider,
    conversationStore: conversationStore,
    messageStore: messageStore,
    postConversationHooks: [
        factExtractionHook,
        graphExtractionHook,
        personalityLearningHook,
    ]
)
```

---

## Provider Enhancement

**Protocol:** `LLMProvider` (`ios/Munin/Core/LLM/LLMProvider.swift`)

The `LLMProvider` protocol is Munin's interface for all LLM backends. Product layers can wrap existing providers with decorator patterns.

### Protocol Definition

```swift
protocol LLMProvider: Sendable {
    func sendMessage(
        messages: [Message],
        tools: [ToolDefinition],
        config: LLMRequestConfig
    ) -> AsyncThrowingStream<StreamChunk, Error>

    func listModels() async throws -> [LLMModel]

    var supportsVision: Bool { get }  // defaults to true
}
```

### Decorator Pattern: Health-Aware Provider

```swift
final class HealthAwareProvider: LLMProvider {
    private let primary: any LLMProvider
    private let fallback: any LLMProvider
    private let healthStore: ProviderHealthStore

    var supportsVision: Bool { primary.supportsVision }

    func sendMessage(
        messages: [Message],
        tools: [ToolDefinition],
        config: LLMRequestConfig
    ) -> AsyncThrowingStream<StreamChunk, Error> {
        AsyncThrowingStream { continuation in
            Task {
                let health = try await healthStore.latestHealth(for: "primary")
                let provider = (health?.isHealthy ?? true) ? primary : fallback

                let stream = provider.sendMessage(
                    messages: messages,
                    tools: tools,
                    config: config
                )
                for try await chunk in stream {
                    continuation.yield(chunk)
                }
                continuation.finish()
            }
        }
    }

    func listModels() async throws -> [LLMModel] {
        try await primary.listModels()
    }
}
```

### Adding a New Provider

1. Create `YourProvider.swift` conforming to `LLMProvider`.
2. Add a case to `ProviderType` in `Core/LLM/ProviderType.swift`.
3. Wire the new case in `AppState.buildAgentLoop()`.

---

## System Prompt Customization

**Component:** `ContextManager` (`ios/Munin/Core/Agent/ContextManager.swift`)

The `ContextManager` assembles the full prompt on each turn. The system prompt is the highest-priority component (never trimmed). Product layers override how the system prompt is built.

### Approach: Override the Personality Prompt

The system prompt is assembled from:

1. Base personality instructions (replaceable)
2. Tool descriptions (from `ToolRegistry`)
3. Memory context (from `MemoryRetriever` + `MemoryFormatter`)
4. User context (time, location, etc.)

To customize the personality, provide a custom system prompt string via `LLMRequestConfig.systemPrompt` or override the prompt-building logic in a `ContextManager` subclass.

### Example: Product-Layer Personality

```swift
let productSystemPrompt = """
You are Odin, a personal AI assistant built on Munin.
Personality: Warm, concise, proactive. Refer to yourself as Odin.
Always greet the user by name when you know it.
When uncertain, ask clarifying questions rather than guessing.
"""

let config = LLMRequestConfig(
    model: "gpt-4o",
    maxTokens: 4096,
    temperature: 0.7,
    systemPrompt: productSystemPrompt
)
```

### Advanced: MemoryFormatter

The `MemoryFormatter` controls how retrieved memories are rendered into the system prompt. Replace it to change how the agent "remembers":

```swift
struct ProductMemoryFormatter: MemoryFormatter {
    func format(memories: [MemoryResult]) -> String {
        // Group by type, add headers, include graph context
        let facts = memories.filter { $0.memory.type == "fact" }
        let events = memories.filter { $0.memory.type == "event" }
        // ... build structured prompt section
    }
}
```

---

## Model Routing

**Component:** `ModelRouter` (Android: `core/routing/ModelRouter.kt`)

The basic router classifies queries by complexity (L1-L4) and maps them to models. Product layers replace this with tuned routing that optimizes cost, quality, and latency.

### Replacing the Router

On Android, `ModelRouter` accepts a `QueryClassifier` and `RoutingConfig`:

```kotlin
class ModelRouter(
    private val classifier: QueryClassifier = QueryClassifier(),
    private val config: RoutingConfig = RoutingConfig(),
)
```

To customize routing:

1. **Custom classifier:** Subclass `QueryClassifier` to change how queries are scored.
2. **Custom config:** Provide a `RoutingConfig` with different model mappings per complexity level and subscription tier.
3. **Full replacement:** Swap the entire `ModelRouter` with your implementation in your dependency injection setup.

### Example: Cost-Optimized Router

```kotlin
class CostOptimizedRouter(
    private val classifier: QueryClassifier = QueryClassifier(),
    private val costTracker: CostTracker,
) {
    fun route(query: String, tier: SubscriptionTier, providerType: ProviderType): RouteDecision {
        val complexity = classifier.classify(query)
        val budgetRemaining = costTracker.remainingBudget()

        // If budget is low, downgrade model tier
        return when {
            budgetRemaining < 0.10 -> RouteDecision(model = "gpt-4o-mini", ...)
            complexity == QueryComplexity.L4 -> RouteDecision(model = "claude-opus-4-20250514", ...)
            else -> RouteDecision(model = "gpt-4o", ...)
        }
    }
}
```

---

## Tool Marketplace

**Protocols:** `AgentTool` (`ios/Munin/Core/Tools/ToolProtocol.swift`) and `ToolProvider` (`ios/Munin/Core/Marketplace/SDK/ToolProvider.swift`)

There are two levels of tool integration:

### Level 1: Built-in Tool (`AgentTool`)

For tools compiled into the app. Minimal interface:

```swift
protocol AgentTool: Sendable {
    var name: String { get }
    var description: String { get }
    var parametersSchema: String { get }  // JSON Schema
    func execute(arguments: String) async throws -> String
}
```

Register with `ToolRegistry`:

```swift
let registry = ToolRegistry()
await registry.register(YourCustomTool())
```

### Level 2: Marketplace Tool (`ToolProvider`)

For sandboxed third-party tools with richer lifecycle:

```swift
protocol ToolProvider: Sendable {
    var manifest: ToolManifest { get }
    func execute(arguments: [String: Any], context: ToolContext) async throws -> ToolOutput
}
```

`ToolManifest` declares name, version, parameters, permissions, and sandbox configuration. `ToolContext` provides scoped storage and logging. `MarketplaceTool` bridges `ToolProvider` to `AgentTool` so the agent loop handles both identically.

### Example: Custom Built-in Tool

```swift
struct StockPriceTool: AgentTool {
    let name = "stock_price"
    let description = "Get the current stock price for a ticker symbol."
    let parametersSchema = """
        {
            "type": "object",
            "properties": {
                "ticker": {"type": "string", "description": "Stock ticker symbol"}
            },
            "required": ["ticker"]
        }
        """

    func execute(arguments: String) async throws -> String {
        struct Args: Decodable { let ticker: String }
        let args = try JSONDecoder().decode(Args.self, from: Data(arguments.utf8))
        let price = try await fetchPrice(ticker: args.ticker)
        return """
            {"ticker": "\(args.ticker)", "price": \(price), "currency": "USD"}
            """
    }
}
```

---

## Content Filtering

**Protocol:** `ContentFilter` (`ios/Munin/Core/ContentFilter/ContentFilterProtocol.swift`)

Content filters evaluate LLM output before it reaches the user. `ContentFilterService` chains multiple filters; implement the protocol to add custom filters.

```swift
protocol ContentFilter: Sendable {
    func filter(_ text: String) async -> FilterResult
}
```

`FilterResult` is `.pass`, `.flagged(reason:)`, or `.blocked(reason:)`.

### Example: Brand-Safety Filter

```swift
struct BrandSafetyFilter: ContentFilter {
    private let blockedPhrases: Set<String>

    func filter(_ text: String) async -> FilterResult {
        let lower = text.lowercased()
        for phrase in blockedPhrases {
            if lower.contains(phrase) {
                return .blocked(reason: "Brand policy violation: contains '\(phrase)'")
            }
        }
        return .pass
    }
}
```

Wire it into the agent loop via `contentFilter`:

```swift
let filterService = ContentFilterService(filters: [
    LocalContentFilter(),
    BrandSafetyFilter(blockedPhrases: ["competitor_name"]),
    ProviderSafetyFilter(provider: provider),
])

let agentLoop = AgentLoop(
    provider: provider,
    // ...
    contentFilter: filterService
)
```

---

## Voice Pipeline

**Protocols:** `SpeechRecognizerProtocol` and `SpeechSynthesizerProtocol` (`ios/Munin/Core/Voice/`)

Both voice components are protocol-based for testability and replacement.

### Speech Recognition

```swift
protocol SpeechRecognizerProtocol: Sendable {
    var isAvailable: Bool { get }
    func requestAuthorization() async -> SpeechAuthStatus
    func startRecognizing() async throws -> AsyncThrowingStream<String, Error>
    func stopRecognizing()
}
```

The open-core ships `LiveSpeechRecognizer` wrapping Apple's `SFSpeechRecognizer`. Replace it with a third-party engine (Whisper, Deepgram, etc.) by conforming to the same protocol.

### Speech Synthesis

```swift
protocol SpeechSynthesizerProtocol: Sendable {
    var isSpeaking: Bool { get }
    func speak(_ text: String) async
    func stop()
}
```

The open-core ships `LiveSpeechSynthesizer` wrapping `AVSpeechSynthesizer`. Replace with ElevenLabs, OpenAI TTS, or any other engine.

### Wiring

`VoiceSessionManager` and `HandsFreeSessionManager` accept these protocols. Inject your implementations at construction time.

---

## Knowledge Storage

**Protocol:** `KnowledgeStorageProvider` (`ios/Munin/Core/Storage/KnowledgeStorageProvider.swift`)

The framework supports multiple storage backends for `CrystalizedTopic` data (consolidated knowledge). Shipped implementations include `LocalFileStorage`, `iCloudStorage`, `GoogleDriveStorage`, and `DropboxStorage`.

```swift
protocol KnowledgeStorageProvider: Sendable {
    var displayName: String { get }
    var isAvailable: Bool { get async }
    func save(_ topic: CrystalizedTopic) async throws
    func load(id: String) async throws -> CrystalizedTopic?
    func listAll() async throws -> [CrystalizedTopic]
    func delete(id: String) async throws -> Bool
    func search(query: String) async throws -> [CrystalizedTopic]
}
```

`KnowledgeStorageManager` coordinates between providers and handles migrations. Add a new backend by conforming to `KnowledgeStorageProvider` and registering it with the manager.

---

## Extension Point Summary

| Extension Point | Protocol / Type | Open-Core Default | Product Layer Replaces With |
|---|---|---|---|
| Memory retrieval | `MemoryRetriever` | `SimpleMemoryRetriever` (keyword) | Embedding search + decay + graph context |
| Post-conversation hooks | `AgentLoop.PostConversationHook` | None (empty array) | Fact extraction, graph extraction, personality learning |
| LLM provider | `LLMProvider` | `OpenAIProvider`, `AnthropicProvider`, `GoogleProvider` | Health-aware decorator, fallback chains, managed proxy |
| System prompt | `LLMRequestConfig.systemPrompt` | Generic assistant prompt | Tuned personality, brand voice |
| Memory formatting | `MemoryFormatter` | Basic text formatting | Structured sections, graph context integration |
| Model routing | `ModelRouter` / `QueryClassifier` | Rules-based complexity classifier | Trained classifier, cost/quality optimizer |
| Tool system | `AgentTool` / `ToolProvider` | Built-in phone + web tools | Custom business tools, marketplace tools |
| Content filtering | `ContentFilter` | `LocalContentFilter` keyword filter | Brand safety, compliance, age-gating |
| Voice recognition | `SpeechRecognizerProtocol` | `LiveSpeechRecognizer` (Apple Speech) | Whisper, Deepgram, cloud STT |
| Voice synthesis | `SpeechSynthesizerProtocol` | `LiveSpeechSynthesizer` (AVSpeechSynthesizer) | ElevenLabs, OpenAI TTS |
| Knowledge storage | `KnowledgeStorageProvider` | `LocalFileStorage` | Custom cloud backends |
| Spending limits | `SpendingGuard` | Per-period cost cap | Tiered limits, org-level budgets |
