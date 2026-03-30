# ADR 002 — Swift Actors over Classes for Shared Mutable State

**Date:** 2026-03-21
**Status:** Accepted

---

## Context

Munin runs concurrent work on every conversation turn: LLM streaming,
tool execution, memory retrieval, and UI updates all overlap. Shared mutable
state (the agent loop, tool registry, schedule manager) must be protected
against data races without introducing lock-based deadlocks.

Swift 6 raises data-race protection to a compile-time guarantee under
`-strict-concurrency=complete`. Code that compiles cleanly under this flag
cannot contain data races at runtime.

---

## Decision

Use **Swift actors** for all components that own shared mutable state.
Classes are reserved for reference-semantics types that require no mutation
after initialisation (or that are `@MainActor`-isolated for UI).

---

## Rationale

**Actors enforce isolation at compile time.** The compiler rejects any attempt
to read or write an actor's mutable properties from outside its executor
without `await`. No manual locking, no `DispatchQueue.sync`, no risk of
forgetting a `lock()` call.

**`AgentLoop` as actor** prevents two simultaneous `sendMessage` calls from
corrupting `currentTask` — the second call simply awaits the actor before
cancelling and replacing the in-flight task.

**`ToolRegistry` as actor** lets tools be registered concurrently from the
`buildAgentLoop()` Task without races on the internal registry dictionary.

**Classes with `@unchecked Sendable`** (e.g. `AppState`) are used only where
`@Observable` requires a class and all mutations are confined to `@MainActor`.
The `@unchecked` annotation is explicitly documented at each use site.

Compared to alternatives:

| Approach | Safety | Ergonomics |
|---|---|---|
| Manual `NSLock` / `os_unfair_lock` | Opt-in, easy to miss | Verbose |
| `DispatchQueue` serial queues | Runtime-only | Verbose, no Swift 6 support |
| Swift actors | Compile-time enforced | Native `async/await` |
| `Sendable` value types | Zero shared state — ideal | Not always possible |

---

## Consequences

- All shared-state components (`AgentLoop`, `ToolRegistry`, `ScheduleManager`,
  `VoiceSessionManager`, etc.) are declared `actor`.
- Methods that must be called from multiple contexts use `nonisolated` where
  the operation is provably safe without actor hopping.
- UI state lives in `@MainActor`-isolated `@Observable` classes, keeping
  SwiftUI updates on the main thread automatically.
- Swift 6 strict concurrency checking (`-strict-concurrency=complete`) is
  enabled in the project build settings and must remain enabled.
