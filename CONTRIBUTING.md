# Contributing to Munin

Thank you for your interest in contributing. This guide covers everything you
need to go from zero to a merged pull request.

---

## Prerequisites

| Requirement | Version |
|---|---|
| Xcode | 16.0 or later |
| iOS Deployment Target | 17.0+ |
| Swift | 6.0 (bundled with Xcode 16) |
| macOS (host) | 14 Sonoma or later |

No other tooling is required — the project has a single dependency (GRDB.swift)
managed via Swift Package Manager.

---

## Build Instructions

**Xcode UI:**
```bash
open ios/PocketAgent.xcodeproj
```
Select the `PocketAgent` scheme and any iOS 17+ simulator, then ⌘R.

**Command line:**
```bash
xcodebuild \
  -scheme PocketAgent \
  -project ios/PocketAgent.xcodeproj \
  -destination 'platform=iOS Simulator,name=iPhone 16e' \
  build
```

---

## Running Tests

**Full suite (585 tests):**
```bash
xcodebuild test \
  -scheme PocketAgent \
  -project ios/PocketAgent.xcodeproj \
  -destination 'platform=iOS Simulator,name=iPhone 16e'
```

**Single test class:**
```bash
xcodebuild test \
  -scheme PocketAgent \
  -project ios/PocketAgent.xcodeproj \
  -destination 'platform=iOS Simulator,name=iPhone 16e' \
  -only-testing PocketAgentTests/AgentLoopTests
```

All tests must pass before opening a pull request.

---

## Code Style

- **Swift 6 strict concurrency** — use `@Sendable`, actors for shared mutable
  state, and structured concurrency (`async/await`, `TaskGroup`).
- **No force unwraps** — use `guard let` / `if let` exclusively.
- **Value types first** — prefer `struct` over `class` where possible.
- **Database column names** use `snake_case`; Swift properties use `camelCase`.
- **Doc comments** on all public APIs: summary verb phrase, `- Parameter:`,
  `- Returns:`, `- Throws:` where applicable.

---

## Adding a Provider

1. Create `ios/PocketAgent/Core/LLM/YourProvider.swift` conforming to
   `LLMProvider`.
2. Implement `sendMessage(messages:tools:config:)` — stream `StreamChunk`
   values via an `AsyncThrowingStream`.
3. Add a `case yourProvider` to `ProviderType` in
   `Core/LLM/ProviderType.swift` and supply `keychainKey` and
   `defaultBaseURL`.
4. Wire the new case in `AppState.buildAgentLoop()` inside the `switch
   providerType` block.

---

## Adding a Tool

1. Create `ios/PocketAgent/Core/Tools/YourTool.swift` conforming to
   `AgentTool`. The `name` property must be a stable, lowercase identifier
   (e.g. `"web_search"`).
2. Register the tool in `AppState.buildAgentLoop()` — call
   `await registry.register(YourTool())` inside the registration `Task`.

Tools that require system permissions should accept a `PermissionManager` in
their initialiser and call `permissionManager.request(_:)` before accessing
device resources. See `LocationTool` for a reference implementation.

---

## Pull Request Process

**Branch naming:**
- `feature/short-description` — new functionality
- `fix/short-description` — bug fixes
- `docs/short-description` — documentation-only changes

**Checklist before opening a PR:**
- [ ] All 585 tests pass locally.
- [ ] New logic is covered by unit tests in `PocketAgentTests/`.
- [ ] Doc comments added to any new public API.
- [ ] No force unwraps, no `TODO` left in core logic.
- [ ] PR description explains *why*, not just *what*.

PRs are squash-merged to keep `master` history clean.

---

## Architecture Overview

```
App/          — AppState (shared observable state + DI root)
Core/
  Agent/      — AgentLoop (LLM ↔ tool orchestration), ContextManager
  LLM/        — LLMProvider protocol + OpenAI/Anthropic implementations
  Tools/      — AgentTool protocol + all tool implementations
  Storage/    — GRDB-backed stores for conversations, messages, memory
  Permissions/— PermissionManager, audit log, device capability gate
  Voice/      — SpeechRecognizer, SpeechSynthesizer, VoiceSessionManager
UI/           — SwiftUI views (Chat, Settings, Voice, Camera, …)
```

See [`docs/decisions/`](docs/decisions/) for Architecture Decision Records
explaining the major design choices.
