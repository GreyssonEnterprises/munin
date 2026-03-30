# Development Plan — Phase 0: Foundation

## Objective
Build the minimum viable agent: a native iOS app that can have a conversation with an LLM via tool-calling, display streaming responses, and persist conversations locally.

## Tasks

### 1. Project Setup
- Create Xcode project (SwiftUI, iOS 17+)
- Configure Swift Package Manager dependencies:
  - `GRDB.swift` — SQLite ORM
  - No other external deps initially (use Foundation/URLSession for networking)
- Set up project structure:
  ```
  PocketAgent/
  ├── App/
  │   └── PocketAgentApp.swift
  ├── Core/
  │   ├── Agent/
  │   │   ├── AgentLoop.swift          # Main agent orchestration
  │   │   ├── ContextManager.swift     # Prompt assembly & token management
  │   │   └── StreamParser.swift       # SSE stream parsing
  │   ├── LLM/
  │   │   ├── LLMProvider.swift        # Protocol
  │   │   ├── OpenAIProvider.swift     # First implementation
  │   │   ├── AnthropicProvider.swift  # Second implementation
  │   │   └── Models.swift             # Message, Tool, etc.
  │   ├── Storage/
  │   │   ├── Database.swift           # GRDB setup & migrations
  │   │   ├── ConversationStore.swift  # Conversation CRUD
  │   │   └── MessageStore.swift       # Message CRUD
  │   └── Tools/
  │       ├── ToolRegistry.swift       # Tool registration & dispatch
  │       └── ToolProtocol.swift       # Tool interface
  ├── UI/
  │   ├── Chat/
  │   │   ├── ChatView.swift           # Main conversation view
  │   │   ├── MessageBubble.swift      # Individual message rendering
  │   │   ├── MessageInput.swift       # Text input + send button
  │   │   └── ToolStatusCard.swift     # Inline tool execution display
  │   ├── Conversations/
  │   │   └── ConversationListView.swift
  │   ├── Settings/
  │   │   ├── SettingsView.swift
  │   │   └── ProviderSetupView.swift
  │   └── Components/
  │       ├── StreamingText.swift      # Animated streaming text display
  │       └── LoadingIndicator.swift
  ├── Resources/
  │   └── Assets.xcassets
  └── Supporting/
      ├── Info.plist
      └── Secrets.swift               # Keychain wrapper
  ```

### 2. Data Layer
- Implement GRDB database setup with migrations
- Create models: `Conversation`, `Message`, `Provider`
- Implement stores: `ConversationStore`, `MessageStore`
- Unit tests for CRUD operations

### 3. LLM Provider Layer
- Define `LLMProvider` protocol:
  - `sendMessage(messages:tools:config:) -> AsyncStream<StreamChunk>`
  - `listModels() -> [Model]`
- Implement `OpenAIProvider`:
  - Chat completions API with streaming (SSE parsing)
  - Tool calling support
  - Error handling (rate limits, auth errors, network failures)
- Implement `AnthropicProvider`:
  - Messages API with streaming
  - Tool use support
- Keychain storage for API keys

### 4. Agent Loop
- Implement core loop:
  1. Receive user input
  2. Build context (system prompt + history)
  3. Send to LLM (streaming)
  4. Parse response chunks
  5. If tool calls: execute tools, collect results, loop
  6. If text: stream to UI
  7. Save conversation
- Token counting (estimate, not exact — use cl100k_base approximation)
- Context window management (truncate oldest messages when approaching limit)
- Cancellation support

### 5. Chat UI
- `ChatView`: ScrollView of messages, auto-scroll on new content
- `MessageBubble`: User vs. assistant styling, markdown rendering
- `MessageInput`: Text field + send button + (future) mic button
- `StreamingText`: Animate text as it streams in
- `ToolStatusCard`: Show tool name, status, result summary inline

### 6. Settings
- Provider configuration screen
- API key entry (with secure text field)
- Model selection dropdown
- Test connection button

## Definition of Done (Phase 0)
- [ ] App launches and shows an empty conversation
- [ ] User can enter a message and receive a streaming response from OpenAI or Anthropic
- [ ] Conversations persist across app restarts
- [ ] User can create new conversations
- [ ] User can switch between conversations
- [ ] API key stored securely in Keychain
- [ ] Basic error handling (no key, network error, rate limit)
- [ ] No crashes on iPhone SE (2020) simulator

## Estimated Effort
- **Solo developer**: 2 weeks
- **Agent-assisted**: 3-5 days (with Claude Code building the implementation)
