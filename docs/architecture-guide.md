# Munin Developer Architecture Guide

> **Version:** 1.0
> **Last updated:** March 2026

This guide is a comprehensive reference to the Munin framework — its components, how they fit together, and how to extend them. If you're building on Munin or contributing to it, start here.

---

## Table of Contents

1. [What is Munin?](#what-is-munin)
2. [The Boundary Principle](#the-boundary-principle)
3. [High-Level Architecture](#high-level-architecture)
4. [The Agent Loop](#the-agent-loop)
5. [Context Manager](#context-manager)
6. [Provider Abstraction Layer](#provider-abstraction-layer)
7. [Tool Framework](#tool-framework)
8. [Memory System](#memory-system)
9. [Voice Pipeline](#voice-pipeline)
10. [Local Storage Layer](#local-storage-layer)
11. [Model Router](#model-router)
12. [Privacy and Security](#privacy-and-security)
13. [Authentication Framework](#authentication-framework)
14. [Geofencing Framework](#geofencing-framework)
15. [Wake Word Detection](#wake-word-detection)
16. [Tool Marketplace SDK](#tool-marketplace-sdk)
17. [Data Model](#data-model)
18. [Platform Strategy](#platform-strategy)
19. [Extension Points](#extension-points)
20. [Architecture Decision Records](#architecture-decision-records)

---

## What is Munin?

Munin is an open-source (Apache 2.0) mobile AI agent runtime. It provides the complete set of primitives needed to build a voice-enabled AI assistant that runs natively on smartphones.

Munin is a **framework**, not an app. It gives you:

- An agent loop that orchestrates LLM calls and tool execution
- A voice interaction pipeline (STT → LLM → TTS)
- A plugin architecture for phone-native and custom tools
- On-device memory and storage
- A provider abstraction so you can connect to any LLM
- Privacy controls that keep data on the device

It does **not** give you a tuned product experience, optimized prompts, managed infrastructure, or a consumer brand. Those are the concerns of whatever product is built on top of Munin.

### The Kubernetes Analogy

Munin's relationship to a product built on it mirrors Kubernetes and OpenShift:

- **Kubernetes** gives you container orchestration primitives
- **OpenShift** adds the enterprise experience, opinionated defaults, and managed service

Similarly:

- **Munin** gives you AI assistant primitives (agent loop, tools, memory, voice)
- A product built on Munin adds the tuned experience (optimized routing, personality, managed API access)

---

## The Boundary Principle

> **If it enables building an AI assistant → Munin (open).**
> **If it makes a specific product great → product layer (proprietary).**

This boundary determines what belongs in the framework:

| Munin (open) | Product layer (proprietary) |
|---|---|
| Basic model router with configurable mapping | Tuned router with cost/quality/latency optimization |
| Memory framework (storage, retrieval, consent) | Enhanced memory (crystallization, proactive recall) |
| Voice interaction loop (STT → LLM → TTS) | Voice personality profiles, latency optimization |
| Action/tool framework | Curated prompt library, prompt chains |
| Provider abstraction (BYOK) | Managed API access, provider relationships |
| Privacy controls, audit logs | Analytics pipeline, abuse prevention |

---

## High-Level Architecture

```
┌─────────────────────────────────────────────────────┐
│                      Munin App                      │
│                                                     │
│  ┌─────────┐  ┌──────────────┐  ┌───────────────┐  │
│  │   UI    │  │  Agent Loop  │  │ Tool Registry │  │
│  │  Layer  │──│   (Core)     │──│               │  │
│  │         │  │              │  │ Phone Tools   │  │
│  └─────────┘  │ ┌──────────┐│  │ Web Tools     │  │
│               │ │ Context   ││  │ Custom Tools  │  │
│               │ │ Manager   ││  └───────────────┘  │
│               │ └──────────┘│                      │
│               │ ┌──────────┐│  ┌───────────────┐  │
│               │ │ Memory   ││  │ LLM Provider  │  │
│               │ │ (SQLite) ││  │ Abstraction   │  │
│               │ └──────────┘│  │               │  │
│               └──────────────┘  │ OpenAI       │  │
│                                 │ Anthropic    │  │
│  ┌──────────────────────────┐   │ Google       │  │
│  │  Voice Pipeline          │   │ Ollama       │  │
│  │  STT ─── TTS ─── Wake   │   │ OpenRouter   │  │
│  └──────────────────────────┘   └───────────────┘  │
│                                                     │
│  ┌─────────────────────────────────────────────────┐│
│  │           Local Storage (SQLite / GRDB)         ││
│  │  Conversations │ Memory │ Tool State │ Config   ││
│  └─────────────────────────────────────────────────┘│
└───────────────────────────┬─────────────────────────┘
                            │ HTTPS / WSS
                     ┌──────────────┐
                     │  LLM APIs    │
                     │  (Cloud)     │
                     └──────────────┘
```

The app is structured as layers:

- **UI Layer** — SwiftUI views (iOS) / Jetpack Compose (Android). Presentation only.
- **Agent Loop** — The core orchestration engine. Receives input, builds context, calls the LLM, executes tools, loops until done.
- **Tool Registry** — Manages available tools and their execution.
- **LLM Provider Abstraction** — Unified interface to any LLM backend.
- **Memory System** — On-device persistent memory with semantic search.
- **Voice Pipeline** — Speech-to-text, text-to-speech, wake word detection.
- **Local Storage** — SQLite database for all persistent state.

### iOS Source Layout

```
ios/PocketAgent/
├── App/            # AppState — shared observable state + dependency injection root
├── Core/
│   ├── Agent/      # AgentLoop, ContextManager — the orchestration engine
│   ├── LLM/        # LLMProvider protocol + OpenAI, Anthropic, Google implementations
│   ├── Tools/      # AgentTool protocol + all built-in tool implementations
│   ├── Storage/    # GRDB-backed stores for conversations, messages, memory
│   ├── Memory/     # Memory extraction, retrieval, semantic search
│   ├── Voice/      # SpeechRecognizer, SpeechSynthesizer, VoiceSessionManager
│   ├── Permissions/# PermissionManager, audit log, device capability gates
│   ├── Marketplace/# Tool marketplace integration
│   ├── Sync/       # Cloud sync layer
│   ├── Network/    # Networking utilities
│   ├── Logging/    # Structured logging
│   ├── Errors/     # AppError-based error handling
│   ├── ContentFilter/ # Content safety filtering
│   └── SpendingGuard/ # API cost tracking and limits
└── UI/             # SwiftUI views — Chat, Settings, Voice, Camera, etc.
```

---

## The Agent Loop

The agent loop is the heart of Munin. It implements the standard agentic cycle used by modern AI assistants:

```
┌─────────────────────────────────────────────┐
│                                             │
│    ┌──────────┐                             │
│    │ 1. INPUT │ (text, voice, image,        │
│    │          │  scheduled trigger)          │
│    └────┬─────┘                             │
│         ▼                                   │
│    ┌───────────────┐                        │
│    │ 2. BUILD      │ system prompt +        │
│    │    CONTEXT     │ memory + history +     │
│    │               │ tool descriptions +    │
│    │               │ user context           │
│    └────┬──────────┘                        │
│         ▼                                   │
│    ┌───────────────┐                        │
│    │ 3. SEND TO    │ selected provider      │
│    │    LLM         │ via Provider           │
│    │               │ Abstraction            │
│    └────┬──────────┘                        │
│         ▼                                   │
│    ┌───────────────┐     ┌──────────────┐   │
│    │ 4. PARSE      │────▶│ Text only?   │   │
│    │    RESPONSE    │     │ → Present    │───┼──▶ Done
│    └────┬──────────┘     └──────────────┘   │
│         ▼                                   │
│    ┌───────────────┐                        │
│    │ 5. EXECUTE    │ run tool(s) from       │
│    │    TOOLS       │ Tool Registry          │
│    └────┬──────────┘                        │
│         ▼                                   │
│    ┌───────────────┐                        │
│    │ 6. COLLECT    │ gather tool outputs    │
│    │    RESULTS     │                        │
│    └────┬──────────┘                        │
│         │                                   │
│         └───────────── Loop back to step 2  │
│                        (with tool results)  │
└─────────────────────────────────────────────┘
```

### Step by Step

1. **Receive input** — Text from the chat UI, transcribed voice, an image, or a scheduled trigger.
2. **Build context** — The Context Manager assembles the full prompt: system prompt, relevant memories, conversation history, tool descriptions, and user context (time, location if permitted).
3. **Send to LLM** — The assembled prompt is sent to the configured provider via the Provider Abstraction Layer. Responses are streamed for perceived responsiveness.
4. **Parse response** — The response may contain plain text, tool calls, or both. If text only, present it to the user and stop.
5. **Execute tools** — If the LLM requested tool calls, execute them via the Tool Registry. Tools run locally (phone APIs) or make HTTP requests (web tools).
6. **Collect results** — Gather tool outputs and feed them back to the LLM.
7. **Loop** — Send tool results back to the LLM and repeat until the LLM produces a final text response with no more tool calls.

### What the Loop Handles

- **Streaming responses** — Tokens are streamed to the UI as they arrive for perceived responsiveness.
- **Multi-step tool chains** — The LLM can call tool A, use the result to call tool B, and so on.
- **Errors and retries** — Network failures, rate limits, and malformed responses are handled with configurable retry logic.
- **Cancellation** — The user can cancel at any point in the loop.
- **Token budgets** — The Context Manager automatically trims context when approaching the model's token limit.

### Implementation

On iOS, the agent loop lives in `ios/PocketAgent/Core/Agent/AgentLoop.swift`. It uses Swift 6 structured concurrency (`async/await`, `AsyncThrowingStream`) for streaming and cancellation.

---

## Context Manager

The Context Manager is responsible for assembling the prompt sent to the LLM on each turn. It manages the token budget and decides what to include.

### Context Assembly Priority

When the total context exceeds the model's token limit, the Context Manager trims in this order (lowest priority trimmed first):

1. **System prompt** (highest priority — always included)
2. **Tool descriptions** (JSON schemas for available tools)
3. **Retrieved memories** (relevant to current conversation)
4. **Recent conversation history** (most recent messages)
5. **Older conversation history** (automatically summarized if needed)

### What Gets Included

| Component | Source | Purpose |
|---|---|---|
| System prompt | Agent personality, instructions, constraints | Defines the assistant's behavior |
| Tool descriptions | Tool Registry (JSON Schema for each tool) | Tells the LLM what tools are available |
| Memory retrieval | Semantic search over the Memory System | Surfaces relevant facts and preferences |
| Conversation history | Recent messages from current conversation | Maintains conversational coherence |
| User context | Time, location (if permitted), recent activity | Grounds responses in the user's situation |

### Token Budget Management

- Hard limit based on the selected model's context window
- Tokens reserved for the response (configurable)
- Automatic summarization of older conversation turns when the budget is tight
- Token counting uses provider-specific tokenizers where available

Implementation: `ios/PocketAgent/Core/Agent/ContextManager.swift`

---

## Provider Abstraction Layer

The Provider Abstraction Layer defines a unified interface for communicating with any LLM backend. This is what makes Munin provider-agnostic and enables the Bring Your Own Key model.

### The LLMProvider Protocol

```swift
protocol LLMProvider {
    func sendMessage(
        messages: [Message],
        tools: [Tool],
        config: ModelConfig
    ) async throws -> AsyncThrowingStream<StreamChunk, Error>

    func listModels() async throws -> [Model]

    var supportsStreaming: Bool { get }
    var supportsToolUse: Bool { get }
    var supportsVision: Bool { get }
}
```

Every provider implementation conforms to this protocol. The agent loop doesn't know or care which provider is active — it just calls `sendMessage`.

### Supported Providers

| Provider | Auth Method | Notes |
|---|---|---|
| OpenAI | API Key | GPT-4o, o3, etc. |
| Anthropic | API Key | Claude Opus, Sonnet |
| Google AI | API Key | Gemini models |
| OpenRouter | API Key | Multi-model gateway |
| Ollama | URL (local) | Self-hosted, local models |
| Groq | API Key | Fast inference |
| Mistral | API Key | Mistral models |
| Custom OpenAI-compatible | URL + Key | Any compatible endpoint |

### Adding a New Provider

1. Create `ios/PocketAgent/Core/LLM/YourProvider.swift` conforming to `LLMProvider`
2. Implement `sendMessage(messages:tools:config:)` — stream `StreamChunk` values via an `AsyncThrowingStream`
3. Add a `case yourProvider` to `ProviderType` in `Core/LLM/ProviderType.swift` and supply `keychainKey` and `defaultBaseURL`
4. Wire the new case in `AppState.buildAgentLoop()` inside the `switch providerType` block

API keys are stored in the OS Keychain (hardware-backed on modern devices), never in plain text or logs.

---

## Tool Framework

The Tool Framework is Munin's plugin architecture. It defines how tools are registered, described to the LLM, and executed.

### The AgentTool Protocol

Every tool conforms to the `AgentTool` protocol:

- **`name`** — A stable, lowercase identifier (e.g., `"web_search"`)
- **`description`** — Human-readable description for the LLM
- **`parameters`** — JSON Schema defining the tool's input parameters
- **`execute()`** — The actual implementation

### Tool Categories

#### Phone-Native Tools (OS APIs)

| Tool | Capability | iOS API | Android API |
|---|---|---|---|
| Camera/Photos | Photo capture, gallery access, OCR | AVFoundation, Vision | CameraX, ML Kit |
| Contacts | Read/write contacts | CNContact | ContactsContract |
| Calendar | Read/create/modify events | EventKit | CalendarContract |
| Reminders | Create reminders with triggers | EventKit / UNNotification | AlarmManager |
| Location | Current location, geocoding | CoreLocation | FusedLocationProvider |
| Clipboard | Read/write clipboard | UIPasteboard | ClipboardManager |
| Files | Read/write in app sandbox | FileManager | SAF / MediaStore |
| Share | Share content to other apps | UIActivityViewController | Intent.ACTION_SEND |
| Health | Read health/fitness data | HealthKit | Health Connect |
| Voice | Speech-to-text, text-to-speech | Speech / AVSpeechSynthesizer | SpeechRecognizer / TTS |
| Notifications | Schedule local notifications | UNUserNotificationCenter | NotificationManager |

#### Web Tools (HTTP-based)

| Tool | Capability |
|---|---|
| Web Search | Search via Brave, DuckDuckGo, or SearXNG |
| Web Fetch | Fetch and extract content from URLs |
| API Calls | Make arbitrary HTTP requests (user-configured) |
| Translation | Real-time translation via LLM or dedicated API |

#### Utility Tools

| Tool | Capability |
|---|---|
| Calculator | Math operations, unit conversions |
| Timer | Set timers and stopwatches |
| QR Code | Generate/scan QR codes |
| Notes | Local note-taking with search |
| Lists | Create and manage lists (grocery, todo, etc.) |

### Adding a Tool

1. Create `ios/PocketAgent/Core/Tools/YourTool.swift` conforming to `AgentTool`
2. Register the tool in `AppState.buildAgentLoop()` — call `await registry.register(YourTool())` inside the registration `Task`

Tools that require device permissions should accept a `PermissionManager` in their initializer and call `permissionManager.request(_:)` before accessing device resources. See `LocationTool` for a reference implementation.

### Tool Execution in the UI

When the agent executes a tool, the UI displays an inline status card (e.g., "Taking photo...", "Checking calendar..."). The first N times a tool is invoked, the user sees a confirmation prompt. After that, they can choose "always allow" for that tool.

---

## Memory System

The Memory System gives the agent persistent knowledge across conversations. Everything is stored on-device in SQLite.

### Memory Types

| Type | Description | Example |
|---|---|---|
| **Semantic** | Key facts, preferences, learned context | "User prefers metric units" |
| **Procedural** | How the user likes things done — learned patterns | "User wants calendar summaries at 7am" |
| **Episodic** | Important events, dates, commitments | "Doctor appointment on April 15" |
| **Conversation archive** | All past conversations, searchable | Full conversation history |

### Memory Operations

| Operation | Description |
|---|---|
| **Auto-extract** | After each conversation, the system extracts and stores notable facts |
| **Semantic search** | Retrieve relevant memories using on-device embeddings (NaturalLanguage framework or CoreML) |
| **Decay and consolidation** | Old memories are summarized and merged over time |
| **User control** | Users can view, edit, and delete any memory via the Memory tab |
| **Export/Import** | Full memory export as JSON for portability |

### Consent Management

The Memory Framework includes built-in consent management. Users can:

- Browse everything the agent remembers about them
- Edit or delete individual memories
- Export all memory data as JSON
- Delete all memories with one tap
- Control what the agent is allowed to remember

Implementation: `ios/PocketAgent/Core/Memory/` and `ios/PocketAgent/Core/Storage/`

---

## Voice Pipeline

The Voice Pipeline enables hands-free interaction with the agent.

### Architecture

```
                    ┌────────────────┐
   Microphone ─────▶│  Wake Word     │
                    │  Detection     │
                    └───────┬────────┘
                            ▼
                    ┌────────────────┐
   Audio stream ───▶│  Speech-to-    │
                    │  Text (STT)    │
                    └───────┬────────┘
                            ▼
                    ┌────────────────┐
                    │  Agent Loop    │ (text in → text out)
                    └───────┬────────┘
                            ▼
                    ┌────────────────┐
                    │  Text-to-      │──────▶ Speaker
                    │  Speech (TTS)  │
                    └────────────────┘
```

### Components

| Component | iOS Implementation | Description |
|---|---|---|
| **SpeechRecognizer** | Apple `Speech` framework (`SFSpeechRecognizer`) | On-device speech-to-text |
| **SpeechSynthesizer** | `AVSpeechSynthesizer` | On-device text-to-speech (entirely local) |
| **VoiceSessionManager** | Custom | Coordinates the full voice interaction cycle |
| **Wake Word Detection** | On-device processing framework | Listens for activation phrase without streaming audio |

### Voice Modes

- **Push-to-talk** — Tap the microphone button to speak
- **Hands-free** — Wake word activates listening; agent speaks responses aloud
- **Voice-first** — Accessibility mode where the agent always speaks responses

Implementation: `ios/PocketAgent/Core/Voice/`

---

## Local Storage Layer

All persistent state is stored on-device in SQLite, accessed via GRDB.swift on iOS and Room on Android.

### Why SQLite?

- Battle-tested, lightweight, full SQL power
- No server dependency
- Encrypted at rest via iOS Data Protection (`NSFileProtectionComplete`)
- Schema control — explicit migrations, not inferred
- Swift 6 concurrency safe (no `NSManagedObject` thread constraints)

See [ADR 001 — GRDB over Core Data](decisions/001-grdb-over-coredata.md) for the full rationale.

### What's Stored

| Store | Contents |
|---|---|
| Conversations | Conversation metadata (title, timestamps, model, provider) |
| Messages | All messages with role, content, tool calls, token counts |
| Memory | Facts, preferences, events, procedures — with embeddings for semantic search |
| Tools | Tool configurations, schemas, enabled state |
| Providers | Provider configurations (type, name, base URL, default model) |
| Scheduled Tasks | One-off and recurring agent tasks |

API keys are **not** stored in SQLite — they live in the OS Keychain with hardware-backed encryption.

### Data Portability

Users can export all their data (conversations, memories, configuration) as JSON at any time. Deletion is also one-tap — delete the app and iOS removes all SQLite data and Keychain entries.

---

## Model Router

The Basic Model Router classifies incoming requests by complexity and routes them to appropriate models.

### Complexity Levels

| Level | Description | Typical Model |
|---|---|---|
| **L1** | Simple — greetings, quick lookups, short answers | Fast, cheap model (e.g., GPT-4o-mini) |
| **L2** | Moderate — multi-step reasoning, summarization | Mid-tier model |
| **L3** | Complex — analysis, creative writing, multi-tool chains | Full-capability model (e.g., GPT-4o, Claude Sonnet) |
| **L4** | Expert — research, long-form generation, specialized domains | Top-tier model (e.g., Claude Opus, o3) |

### Configuration

The model mapping is fully configurable. Users (or product layers built on Munin) can:

- Map each complexity level to any model from any provider
- Adjust the classification thresholds
- Override routing for specific use cases

The router that ships with Munin is a simple rules-based classifier. Products built on Munin can replace it with more sophisticated routing (e.g., trained classifiers that optimize cost/quality/latency tradeoffs).

---

## Privacy and Security

Privacy is foundational to Munin, not an afterthought.

### Core Guarantees

- **Zero telemetry by default** — no analytics, no crash reporting unless the user opts in
- **Local-first memory** — all memories stored on-device in encrypted SQLite
- **API key isolation** — keys stored in OS Keychain, never logged, never in crash reports
- **No intermediary server** — conversations go directly from the device to the LLM provider
- **No account required** — no user registration, no server-side storage, no tracking
- **Fully auditable** — the source is open; every privacy claim is verifiable

### Threat Mitigations

| Threat | Mitigation |
|---|---|
| API key theft | OS Keychain (hardware-backed), never in plain text or logs |
| Prompt injection via tool results | Tool outputs sanitized before inclusion in context |
| Malicious custom tools | Sandboxed execution, explicit URL allowlisting, no arbitrary code execution |
| Data exfiltration | No telemetry, memory never leaves device, API calls only to configured providers |
| Man-in-the-middle | HTTPS with certificate pinning for known providers |
| Physical device access | Biometric/passcode lock option, SQLite encrypted at rest |
| Excessive permissions | Permissions requested incrementally and contextually explained |

### User-Facing Privacy Controls

- **Tool audit log** — "Your assistant did these things today"
- **Memory dashboard** — browse, edit, delete anything the agent remembers
- **"What did you hear?" log** — review voice interaction history
- **Data export** — full JSON export of all data
- **One-tap deletion** — delete everything
- **Spending guard** — configurable monthly API spending limit with warnings at 50%, 80%, 100%

See [PRIVACY.md](../PRIVACY.md) for the full privacy policy.

---

## Authentication Framework

The Authentication Framework provides scaffolding for login/signup flows and OAuth integration patterns. It handles:

- API key entry and validation flows
- OAuth PKCE integration (e.g., for OpenRouter one-tap auth)
- Guided onboarding for non-technical users ("Which AI brain do you want to use?")
- Provider connection testing ("Send a test message to verify your key works")

This is framework scaffolding — the actual authentication UX is the responsibility of the product built on Munin.

---

## Geofencing Framework

The Geofencing Framework provides an API for defining location-based behavior triggers:

- **Quiet zones** — Areas where the agent automatically mutes or reduces notifications (e.g., hospitals, theaters)
- **Location triggers** — Activate specific behaviors when entering/leaving a zone (e.g., "remind me to buy milk when I'm near the grocery store")
- **Privacy zones** — Locations where the agent stops recording context

The framework provides the mechanism; products built on Munin define the policies.

---

## Wake Word Detection

The Wake Word Detection framework enables hands-free activation:

- On-device processing — no audio streamed to external servers for wake word detection
- Configurable wake phrase
- Low-power listening mode
- Privacy-critical — all processing happens locally, which is why this component is open and auditable

---

## Tool Marketplace SDK

The Tool Marketplace SDK enables third-party developers to build, test, and distribute custom tools for Munin.

### SDK Components

| Package | Description |
|---|---|
| `@munin/tool-sdk` | TypeScript SDK — base classes, types, testing utilities |
| `@munin/cli` | CLI for scaffolding, validating, testing, and packaging tools |

### How Tools Work

1. **Declare** your tool in `manifest.json` — name, parameters, permissions
2. **Implement** by extending `MuninTool` and writing an `execute()` method
3. **Test** with `MockAgentContext` and `bun test`
4. **Package** with `munin-tools package` for marketplace submission

### Quick Start

```bash
bun install -g @munin/cli
munin-tools init my_tool
cd my_tool
bun install
bun test
munin-tools validate
munin-tools package
```

Full documentation: [SDK README](../sdk/README.md) | [Getting Started](../sdk/docs/getting-started.md) | [Manifest Reference](../sdk/docs/manifest-reference.md) | [API Reference](../sdk/docs/api-reference.md)

---

## Data Model

The SQLite schema underpins all persistent state. Here are the core tables:

### Conversations

```sql
CREATE TABLE conversations (
    id TEXT PRIMARY KEY,
    title TEXT,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    model_id TEXT,
    provider_id TEXT,
    metadata TEXT -- JSON
);
```

### Messages

```sql
CREATE TABLE messages (
    id TEXT PRIMARY KEY,
    conversation_id TEXT NOT NULL REFERENCES conversations(id),
    role TEXT NOT NULL,        -- 'user', 'assistant', 'system', 'tool'
    content TEXT,
    tool_calls TEXT,           -- JSON array of tool calls
    tool_call_id TEXT,         -- For tool response messages
    created_at INTEGER NOT NULL,
    tokens_in INTEGER,
    tokens_out INTEGER,
    model_id TEXT
);
```

### Memory

```sql
CREATE TABLE memories (
    id TEXT PRIMARY KEY,
    type TEXT NOT NULL,        -- 'fact', 'preference', 'event', 'procedure'
    content TEXT NOT NULL,
    source_conversation_id TEXT,
    created_at INTEGER NOT NULL,
    last_accessed INTEGER,
    access_count INTEGER DEFAULT 0,
    importance REAL DEFAULT 0.5,
    embedding BLOB,            -- Vector embedding for semantic search
    metadata TEXT              -- JSON
);
```

### Tools

```sql
CREATE TABLE tools (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    category TEXT NOT NULL,    -- 'phone', 'web', 'utility', 'custom'
    description TEXT,
    schema TEXT NOT NULL,      -- JSON Schema for parameters
    enabled INTEGER DEFAULT 1,
    config TEXT,               -- JSON tool-specific configuration
    created_at INTEGER NOT NULL
);
```

### Providers

```sql
CREATE TABLE providers (
    id TEXT PRIMARY KEY,
    type TEXT NOT NULL,        -- 'openai', 'anthropic', 'google', etc.
    name TEXT NOT NULL,
    api_key TEXT,              -- Encrypted, stored in Keychain (not here)
    base_url TEXT,
    default_model TEXT,
    config TEXT,               -- JSON
    created_at INTEGER NOT NULL
);
```

---

## Platform Strategy

iOS and Android are **native implementations of the same specification**:

| Shared (by spec) | Platform-specific |
|---|---|
| Agent loop protocol | Swift 6 (iOS) / Kotlin (Android) |
| Tool interface contracts (JSON Schema) | SwiftUI / Jetpack Compose |
| Data model (SQLite schemas) | GRDB.swift / Room |
| LLM provider protocol | OS-specific APIs (HealthKit vs Health Connect, etc.) |
| Memory system semantics | Keychain / Android Keystore |

This is intentional. Cross-platform frameworks compromise on:

- Deep OS integration (HealthKit, Siri Shortcuts, Android Intents)
- Performance on low-end devices
- Native feel and conventions

The minimum targets are **iOS 17 / iPhone SE (2020)** and **Android 10**, ensuring broad device reach while maintaining access to modern APIs.

---

## Extension Points

Munin is designed to be extended at several layers:

| Extension Point | How | Documentation |
|---|---|---|
| **Add an LLM provider** | Implement `LLMProvider` protocol | [Contributing: Adding a Provider](../CONTRIBUTING.md#adding-a-provider) |
| **Add a built-in tool** | Implement `AgentTool` protocol | [Contributing: Adding a Tool](../CONTRIBUTING.md#adding-a-tool) |
| **Build a marketplace tool** | Use the Tool SDK | [SDK Documentation](../sdk/README.md) |
| **Replace the model router** | Swap the router implementation in `AppState` | Conform to router protocol |
| **Enhance the memory system** | Extend memory extraction/retrieval | Build on `Core/Memory/` |
| **Customize the voice pipeline** | Swap STT/TTS implementations | Build on `Core/Voice/` |
| **Build a product on Munin** | Use Munin as a dependency, add your product layer | This guide |

---

## Architecture Decision Records

Major design decisions are documented as ADRs in [`docs/decisions/`](decisions/):

| ADR | Decision |
|---|---|
| [001](decisions/001-grdb-over-coredata.md) | GRDB.swift over Core Data — explicit schema control, Swift 6 concurrency safety |
| [002](decisions/002-actors-over-classes.md) | Actors over classes — Swift concurrency for shared mutable state |
| [003](decisions/003-native-per-platform.md) | Native per platform — no cross-platform frameworks |
| [004](decisions/004-single-dependency.md) | Single dependency (GRDB) — minimize third-party risk |

---

## Further Reading

- [Technical Specification](SPEC.md) — Full spec with UX design, security model, and monetization strategy
- [Roadmap](ROADMAP.md) — Development phases and milestones
- [Contributing](../CONTRIBUTING.md) — Build instructions, code style, and PR process
- [Privacy Policy](../PRIVACY.md) — Complete privacy documentation
- [Tool SDK](../sdk/README.md) — Build custom tools
