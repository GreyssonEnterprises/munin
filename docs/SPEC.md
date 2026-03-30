# Munin — Technical Specification

> **Version**: 0.1.0 (Draft)
> **Created**: 2026-03-18
> **Author**: Grimm Greysson / Bob (AI)

---

## 1. Vision

Munin is a native mobile application that provides an extensible AI agent runtime for smartphones. It targets the billions of mobile-only users worldwide who lack access to desktop computing but would benefit enormously from agentic AI capabilities — not just chat, but tools, memory, automation, and contextual assistance.

### Core Thesis

The LLM lives in the cloud. The phone doesn't need to be smart — it needs to be *organized*. A well-architected orchestrator on the phone, combined with cloud LLM APIs and phone-native tools, creates an agent as capable as anything running on a desktop — with tools a desktop doesn't have.

### Design Principles

1. **Mobile-first, not mobile-adapted** — Every decision optimized for phone constraints and capabilities
2. **Non-technical users first** — UX designed for people who don't know what an API key is
3. **Bring Your Own Brain** — Multi-provider LLM support, no lock-in
4. **Privacy by default** — Memory stays on-device, tools run locally when possible
5. **Works on bad connections** — Graceful degradation, offline memory, queued operations
6. **Affordable** — Free tier that's genuinely useful, paid tier that's worth it

---

## 2. Target Audience

### Primary: Mobile-Only Users (Global)

- **Who**: People in developing economies, students, gig workers, small business owners, elderly users — anyone whose smartphone is their primary or only computing device
- **Technical level**: Can install apps, use messaging apps, take photos. NOT developers.
- **Connectivity**: Often metered data, spotty coverage, Wi-Fi when available
- **Economic context**: Price-sensitive. A $20/month subscription is a significant expense.

### Secondary: Power Users Who Want Portability

- **Who**: Developers, knowledge workers who want their agent runtime portable
- **Technical level**: Can configure API keys, understand tool concepts
- **Use case**: Field companion to their desktop agent setup (OpenClaw, Claude Code, etc.)

### Design Implications

| Constraint | Implication |
|-----------|-------------|
| Non-technical users | Onboarding must explain concepts simply. "AI helper that can do things for you." No jargon. |
| Metered data | Token-efficient prompts. Batch operations. Aggressive response caching. |
| Small screens | Conversational UI. Cards for rich output. Progressive disclosure. |
| Multiple languages | i18n from day one. LLM handles translation, but UI chrome needs localization. |
| Privacy concerns | Clear data residency communication. Everything stays on phone unless user explicitly shares. |
| Low-end devices | Minimum target: iPhone SE (2020) / Android 10. Light memory footprint. |

---

## 3. Architecture

### 3.1 High-Level Architecture

```
┌─────────────────────────────────────────────────────┐
│                    Munin App                   │
│                                                       │
│  ┌─────────┐  ┌──────────────┐  ┌─────────────────┐ │
│  │   UI    │  │  Agent Loop   │  │   Tool Registry  │ │
│  │ Layer   │──│  (Core)       │──│                   │ │
│  │         │  │               │  │  Phone Tools      │ │
│  └─────────┘  │  ┌─────────┐ │  │  Web Tools        │ │
│               │  │ Context  │ │  │  Custom Tools     │ │
│               │  │ Manager  │ │  └─────────────────┘ │
│               │  └─────────┘ │                        │
│               │  ┌─────────┐ │  ┌─────────────────┐ │
│               │  │ Memory   │ │  │  LLM Provider    │ │
│               │  │ (SQLite) │ │  │  Abstraction      │ │
│               │  └─────────┘ │  │                   │ │
│               └──────────────┘  │  OpenAI            │ │
│                                  │  Anthropic         │ │
│                                  │  Google            │ │
│                                  │  Ollama/Local      │ │
│                                  │  OpenRouter        │ │
│                                  └─────────────────┘ │
│                                                       │
│  ┌─────────────────────────────────────────────────┐ │
│  │              Local Storage (SQLite)              │ │
│  │  Conversations │ Memory │ Tool State │ Config    │ │
│  └─────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────┘
                         │
                    HTTPS / WSS
                         │
                  ┌──────────────┐
                  │  LLM APIs    │
                  │  (Cloud)     │
                  └──────────────┘
```

### 3.2 Core Components

#### Agent Loop

The heart of the system. Implements an agentic loop:

1. **Receive input** (text, voice, image, scheduled trigger)
2. **Build context** (system prompt + memory + conversation history + tool descriptions)
3. **Send to LLM** (selected provider)
4. **Parse response** (text, tool calls, or both)
5. **Execute tools** (if tool calls present)
6. **Collect results** (tool outputs)
7. **Loop** (send tool results back to LLM, repeat until no more tool calls)
8. **Present output** (render final response to user)

The loop must handle:
- Streaming responses (for perceived responsiveness)
- Multi-step tool chains (LLM calls tool A, uses result to call tool B)
- Errors and retries (network failures, rate limits, malformed responses)
- Cancellation (user can stop at any point)
- Token budgets (automatic context trimming when approaching limits)

#### Context Manager

Responsible for assembling the prompt sent to the LLM:

- **System prompt**: Agent personality, instructions, available tools
- **Memory retrieval**: Relevant memories surfaced via semantic search
- **Conversation history**: Recent messages, with automatic compaction for long conversations
- **Tool descriptions**: JSON schemas for available tools
- **User context**: Time, location (if permitted), recent activity

Token budget management:
- Hard limit based on model's context window
- Reserve tokens for response
- Priority: system prompt > tools > memory > recent history > older history
- Automatic summarization of older conversation turns

#### Memory System

SQLite-based persistent memory:

- **Conversation archive**: All conversations, searchable
- **Semantic memory**: Key facts, preferences, learned context (with embeddings for retrieval)
- **Procedural memory**: "How the user likes things done" — learned patterns
- **Episodic memory**: Important events, dates, commitments

Memory operations:
- **Auto-extract**: After each conversation, extract and store notable facts
- **Semantic search**: Retrieve relevant memories for current context (local embedding model or API)
- **Decay and consolidation**: Old memories get summarized/merged over time
- **User control**: Users can view, edit, and delete any memory
- **Export/Import**: Full memory export as JSON for portability

#### Tool Registry

Modular tool system with categories:

**Phone-Native Tools** (use OS APIs):
| Tool | Capability | iOS API | Android API |
|------|-----------|---------|-------------|
| Camera/Photos | Take photo, access gallery, OCR | AVFoundation, Vision | CameraX, ML Kit |
| Contacts | Read/write contacts | CNContact | ContactsContract |
| Calendar | Read/create/modify events | EventKit | CalendarContract |
| Reminders | Create reminders with triggers | EventKit/UNNotification | AlarmManager |
| Location | Current location, geocoding | CoreLocation | FusedLocationProvider |
| Clipboard | Read/write clipboard | UIPasteboard | ClipboardManager |
| Files | Read/write in app sandbox | FileManager | SAF/MediaStore |
| Share | Share content to other apps | UIActivityViewController | Intent.ACTION_SEND |
| Health | Read health/fitness data | HealthKit | Health Connect |
| Voice | Speech-to-text, text-to-speech | Speech/AVSpeechSynthesizer | SpeechRecognizer/TTS |
| Notifications | Schedule local notifications | UNUserNotificationCenter | NotificationManager |

**Web Tools** (HTTP-based):
| Tool | Capability |
|------|-----------|
| Web Search | Search the internet (Brave, DuckDuckGo, SearXNG) |
| Web Fetch | Fetch and extract content from URLs |
| API Calls | Make arbitrary HTTP requests (user-configured) |
| Translation | Real-time translation via LLM or dedicated API |

**Utility Tools**:
| Tool | Capability |
|------|-----------|
| Calculator | Math operations, unit conversions |
| Timer | Set timers and stopwatches |
| QR Code | Generate/scan QR codes |
| Notes | Local note-taking with search |
| Lists | Create and manage lists (grocery, todo, etc.) |

**Custom Tools** (extensibility):
- Users (or power users) can define custom tools via JSON schema
- Tool definitions include: name, description, parameters, execution type (local function, HTTP endpoint, or Siri Shortcut/Android Intent)
- Marketplace for community-created tools (future)

#### LLM Provider Abstraction

Unified interface for multiple LLM providers:

```
Protocol LLMProvider {
    func sendMessage(messages: [Message], tools: [Tool], config: ModelConfig) async throws -> AsyncStream<StreamChunk>
    func listModels() async throws -> [Model]
    var supportsStreaming: Bool
    var supportsToolUse: Bool
    var supportsVision: Bool
}
```

Supported providers:
| Provider | Auth | Notes |
|---------|------|-------|
| OpenAI | API Key | GPT-4o, o3, etc. |
| Anthropic | API Key | Claude Opus, Sonnet |
| Google AI | API Key | Gemini models |
| OpenRouter | API Key | Multi-model gateway |
| Ollama | URL | Self-hosted, local models |
| Groq | API Key | Fast inference |
| Mistral | API Key | Mistral models |
| Custom OpenAI-compatible | URL + Key | Any compatible endpoint |

**Guided setup**: For non-technical users, provide step-by-step onboarding:
- "Which AI brain do you want to use?"
- Visual provider picker with pricing info
- Direct links to sign up and get API keys
- Test connection with a sample message

### 3.3 Data Model

```sql
-- Conversations
CREATE TABLE conversations (
    id TEXT PRIMARY KEY,
    title TEXT,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    model_id TEXT,
    provider_id TEXT,
    metadata TEXT -- JSON
);

-- Messages
CREATE TABLE messages (
    id TEXT PRIMARY KEY,
    conversation_id TEXT NOT NULL REFERENCES conversations(id),
    role TEXT NOT NULL, -- 'user', 'assistant', 'system', 'tool'
    content TEXT,
    tool_calls TEXT, -- JSON array of tool calls
    tool_call_id TEXT, -- For tool response messages
    created_at INTEGER NOT NULL,
    tokens_in INTEGER,
    tokens_out INTEGER,
    model_id TEXT
);

-- Memory
CREATE TABLE memories (
    id TEXT PRIMARY KEY,
    type TEXT NOT NULL, -- 'fact', 'preference', 'event', 'procedure'
    content TEXT NOT NULL,
    source_conversation_id TEXT,
    created_at INTEGER NOT NULL,
    last_accessed INTEGER,
    access_count INTEGER DEFAULT 0,
    importance REAL DEFAULT 0.5,
    embedding BLOB, -- Vector embedding for semantic search
    metadata TEXT -- JSON
);

-- Tool configurations
CREATE TABLE tools (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    category TEXT NOT NULL, -- 'phone', 'web', 'utility', 'custom'
    description TEXT,
    schema TEXT NOT NULL, -- JSON Schema for parameters
    enabled INTEGER DEFAULT 1,
    config TEXT, -- JSON - tool-specific configuration
    created_at INTEGER NOT NULL
);

-- LLM Provider configs
CREATE TABLE providers (
    id TEXT PRIMARY KEY,
    type TEXT NOT NULL, -- 'openai', 'anthropic', 'google', etc.
    name TEXT NOT NULL,
    api_key TEXT, -- Encrypted, stored in Keychain
    base_url TEXT,
    default_model TEXT,
    config TEXT, -- JSON
    created_at INTEGER NOT NULL
);
```

---

## 4. Tech Stack

### iOS (Primary PoC)

| Layer | Technology | Rationale |
|-------|-----------|-----------|
| Language | **Swift 6** | Native performance, modern concurrency, best iOS API access |
| UI | **SwiftUI** | Declarative, less code, good for chat interfaces |
| Persistence | **SQLite** (via GRDB.swift) | Battle-tested, lightweight, full SQL power, no server |
| Networking | **URLSession** + async/await | Native, efficient, handles streaming |
| Embeddings | **NaturalLanguage framework** or CoreML | On-device semantic search without API calls |
| Keychain | **Security framework** | Secure storage for API keys |
| Speech | **Speech framework** | On-device STT |
| TTS | **AVSpeechSynthesizer** | On-device text-to-speech |
| Camera | **AVFoundation** + **Vision** | Photo capture + on-device OCR |
| Minimum target | **iOS 17** | Balances modern APIs with device reach |

### Android (Phase 2)

| Layer | Technology | Rationale |
|-------|-----------|-----------|
| Language | **Kotlin** | Modern, concise, first-class Android support |
| UI | **Jetpack Compose** | Declarative UI, parallels SwiftUI |
| Persistence | **SQLite** (via Room) | Same data model, different ORM |
| Networking | **Ktor** or **OkHttp** | Efficient streaming support |
| Embeddings | **ML Kit** or on-device model | Local semantic search |

### Shared (Specification Level)

The iOS and Android apps are **native implementations of the same specification**, not cross-platform code sharing. This means:
- Same agent loop protocol
- Same tool interface contracts (JSON Schema)
- Same data model (SQLite schemas)
- Same LLM provider protocol
- Same memory system semantics
- **Different implementations** — idiomatic to each platform

This is intentional. Cross-platform frameworks (React Native, Flutter) compromise on:
- Deep OS integration (HealthKit, Siri Shortcuts, Android Intents)
- Performance on low-end devices
- Native feel and conventions

---

## 5. UX Design

### 5.1 Core Interface

**Primary view**: Conversational interface (chat-like)
- Familiar pattern for non-technical users (everyone uses messaging apps)
- Agent responses rendered as rich cards when appropriate (not just text)
- Tool execution shown as inline status cards ("📸 Taking photo...", "📅 Checking calendar...")
- Voice input always available via floating microphone button

**Navigation**:
- Bottom tabs: **Chat** | **Scheduled** | **Memory** | **Settings**
- Chat: Main agent interface, conversation list
- Scheduled: View, create, edit, and manage scheduled/recurring agent tasks
- Memory: Browse and manage what the agent remembers about you
- Settings: Provider config, tools, appearance, data management

### 5.2 Onboarding Flow

Critical for non-technical users. Must be:
- **3 screens maximum** before first use
- **Skip-friendly** — can explore before configuring
- **Jargon-free** — "AI brain" not "LLM provider"

Flow:
1. **Welcome** — "Your personal AI assistant that can actually do things." Show 3 example use cases.
2. **Connect an AI brain** — Provider picker with "Recommended: OpenAI (most affordable for getting started)" or "Try free with [community provider]". Step-by-step key setup with screenshots.
3. **Permissions** — Request only what's needed now, explain each clearly. "Allow camera so your assistant can read documents for you."
4. **First conversation** — Pre-seeded with "Hi! I'm your Munin. Try asking me to..." with suggested prompts.

### 5.3 Accessibility

- VoiceOver/TalkBack full support
- Dynamic Type / system font scaling
- High contrast mode
- Voice-first interaction option (agent speaks responses aloud)
- Right-to-left language support

### 5.4 Safety & Trust UI

For non-technical users, trust is paramount:
- **Every tool execution shows a confirmation card** (first N times, then "always allow" option)
- **Memory is browseable** — "Your assistant remembers:" with edit/delete
- **Data stays on phone** badge visible in settings
- **No account required** — BYOK, not SaaS

---

## 6. Security Model

### 6.1 Threat Model

| Threat | Mitigation |
|--------|-----------|
| API key theft | Stored in OS Keychain (hardware-backed on modern devices), never in plain text or logs |
| Prompt injection via tool results | Tool outputs sanitized before inclusion in context. LLM instructed to treat tool results as data, not instructions |
| Malicious custom tools | Custom tools run in a sandboxed context. Network tools require explicit URL allowlisting. No arbitrary code execution |
| Data exfiltration | No telemetry sent without consent. Memory never leaves device. API calls only to configured providers |
| Man-in-the-middle | All API calls over HTTPS with certificate pinning for known providers |
| Physical device access | Biometric/passcode lock option for the app. Memory encrypted at rest (SQLite encryption) |
| Excessive permissions | Permissions requested incrementally, explained in context. Tools disabled if permission revoked |

### 6.2 Privacy Architecture

- **Zero telemetry by default** — No analytics, no crash reporting unless user opts in
- **Local-first memory** — All memories stored on-device in encrypted SQLite
- **API key isolation** — Keys stored in Keychain, never logged, never included in crash reports
- **Conversation privacy** — Conversations sent to LLM provider (necessary for function), but never to us
- **No account system** — No user registration, no server-side storage, no tracking
- **Data export** — Full export of all data (conversations, memories, config) in open JSON format
- **Data deletion** — One-tap delete all data, with confirmation

### 6.3 Non-Technical User Protections

- **Permission explanations** in plain language: "This lets your assistant read your calendar to help schedule things"
- **Tool audit log** — "Your assistant did these things today:" visible in the app
- **Spending guard** — Configurable monthly API spending limit with warnings at 50%, 80%, 100%
- **Model cost display** — Show estimated cost per message based on token count and model pricing

---

## 7. Monetization Strategy

### Principles

1. **Never paywall core functionality** — The agent loop, memory, and basic tools must be free
2. **Don't make the user the product** — No ads, no data selling, ever
3. **Accessible pricing** — Must not be prohibitive for target audience in developing economies
4. **Value-aligned** — Pay for convenience and premium features, not for basic utility

### Revenue Model: Freemium + Optional Managed Service

#### Free Tier (BYOK — Bring Your Own Key)
- Full agent runtime
- All phone-native tools
- All web tools
- Unlimited local memory
- Unlimited conversations
- Custom tool support
- User provides their own LLM API key
- Community support

**This is the real product.** The free tier must be excellent.

#### Premium Tier ($3-5/month, regionally priced)
- **Managed API access** — We provide the LLM connection (no API key setup needed)
  - Bundled token allowance (enough for ~50-100 messages/day)
  - Multi-model access (auto-routes to best model for task)
  - No signup at OpenAI/Anthropic/Google needed
- **Cloud memory sync** — Encrypted backup and sync of memories across devices
- **Premium tools** — Advanced integrations (email, cloud storage, etc.)
- **Priority support**

#### Why This Works
- **BYOK users pay nothing** — They're paying their LLM provider directly. We don't need to subsidize them.
- **Managed users pay for convenience** — The value is "no API key setup, just works." Worth $3-5/month.
- **Regional pricing** — $1/month in India, $3/month in Brazil, $5/month in US/EU. Stripe supports this.
- **We aggregate API costs** — Bulk API pricing from providers means margin on managed access.
- **No adversarial incentives** — We don't profit from user data or engagement metrics.

#### Future Revenue Streams
- **Tool Marketplace** — Community tool marketplace, 70/30 revenue share (like app stores but fairer)
- **Enterprise/Team tier** — Shared tool configurations, managed deployment for organizations
- **White-label** — License the runtime for other apps/services to embed

### Licensing

- **AGPLv3** for the core runtime — Ensures it stays open, requires derivative works to be open
- **CLA (Contributor License Agreement)** — Allows dual licensing for enterprise/white-label
- **Tool SDK**: MIT — Low friction for tool creators
- **Premium features**: Proprietary server-side components (sync service, managed API proxy)

---

## 8. Development Roadmap

### Phase 0: Foundation (Weeks 1-2) ← CURRENT
- [x] Repository setup
- [ ] Architecture documentation (this doc)
- [ ] Project structure and build system (Xcode project, SPM dependencies)
- [ ] Core data model (SQLite schema, GRDB setup)
- [ ] LLM provider abstraction (protocol + OpenAI implementation)
- [ ] Basic agent loop (message → LLM → response, no tools yet)
- [ ] Minimal chat UI (conversation view, message input, streaming responses)

### Phase 1: Core Agent (Weeks 3-4)
- [ ] Tool system (registry, JSON Schema validation, execution)
- [ ] First tools: web search, web fetch, calculator
- [ ] Context manager (token counting, history trimming)
- [ ] Conversation persistence (SQLite)
- [ ] Multiple conversations
- [ ] Basic settings (provider config, model selection)
- [ ] Scheduled Tasks tab (UI scaffolding + data model)
  - [ ] ScheduledTask SQLite table and store
  - [ ] ScheduledTaskListView (list upcoming, past, recurring)
  - [ ] CreateScheduledTaskView (one-off and recurring)
  - [ ] Local notification scheduling for task triggers
  - [ ] Background task execution via iOS background modes

### Phase 2: Phone Native (Weeks 5-6)
- [ ] Camera tool (photo capture, OCR via Vision framework)
- [ ] Calendar tool (read/write via EventKit)
- [ ] Contacts tool (read via CNContact)
- [ ] Reminders tool (create via EventKit)
- [ ] Location tool (current location via CoreLocation)
- [ ] Permission request flow (contextual, with explanations)

### Phase 3: Memory & Intelligence (Weeks 7-8)
- [ ] Memory system (fact extraction, storage, retrieval)
- [ ] Semantic search (on-device embeddings via NaturalLanguage framework)
- [ ] Memory browsing UI
- [ ] Context-aware tool suggestions
- [ ] Conversation search

### Phase 4: Voice & Accessibility (Weeks 9-10)
- [ ] Voice input (Speech framework)
- [ ] Voice output (AVSpeechSynthesizer)
- [ ] Hands-free mode
- [ ] VoiceOver support
- [ ] Dynamic Type support
- [ ] i18n framework (start with English, Spanish, Portuguese, Hindi)

### Phase 5: Polish & Safety (Weeks 11-12)
- [ ] Onboarding flow
- [ ] Spending guard (API cost tracking and limits)
- [ ] Tool audit log
- [ ] Data export/import
- [ ] Security audit (API key handling, data encryption)
- [ ] App Store submission prep

### Phase 6: Android (Weeks 13-18)
- [ ] Kotlin/Compose project setup
- [ ] Port core components (agent loop, tools, memory, providers)
- [ ] Android-specific tools (Intents, widgets)
- [ ] Play Store submission

### Phase 7: Premium Features (Weeks 19-24)
- [ ] Managed API proxy service (server-side)
- [ ] Cloud memory sync
- [ ] Regional pricing setup
- [ ] Premium tool integrations
- [ ] Tool marketplace foundation

---

## 9. Success Metrics

| Metric | Target (6 months) | Target (12 months) |
|--------|-------------------|---------------------|
| GitHub stars | 1,000 | 10,000 |
| App downloads (iOS) | 5,000 | 50,000 |
| Daily active users | 500 | 10,000 |
| Premium conversion | 5% | 8% |
| Countries with users | 20 | 50 |
| Community tools | 10 | 100 |
| Crash-free rate | 99.5% | 99.9% |

---

## 10. Open Questions

1. **Embedding model for on-device semantic search** — Apple's NaturalLanguage framework has sentence embeddings but they may not be high quality enough. Alternative: ship a small ONNX model (~50MB). Need to test.

2. **Free tier LLM access** — Should we offer any free managed LLM access for users who can't afford API keys? Could partner with providers or use open-weight models via managed inference.

3. **Siri/Shortcuts integration** — Deep integration with Siri Shortcuts would let users trigger Munin from other apps. Worth the complexity for PoC?

4. **Widget support** — iOS widgets for quick interactions. Nice to have but scope creep risk.

5. **iPad optimization** — Multi-column layout for iPad? Or phone layout scaled up initially?

6. **App Clips** — iOS App Clips for "try before install"? Could lower acquisition friction.

7. **Offline LLM** — Should we support on-device models (via llama.cpp / MLX)? Dramatically increases accessibility but quality trade-off.
