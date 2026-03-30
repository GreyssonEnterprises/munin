# ADR 003 — Native Per-Platform Implementation (Swift / Kotlin)

**Date:** 2026-03-21
**Status:** Accepted

---

## Context

Munin targets iOS initially, with Android as a future platform. The
team evaluated three implementation strategies:

1. **Native per-platform** — Swift + SwiftUI for iOS, Kotlin + Jetpack Compose
   for Android.
2. **Cross-platform framework** — React Native, Flutter, or Xamarin sharing a
   single codebase across both platforms.
3. **Web wrapper** — a WKWebView-hosted PWA with a thin native shell.

The core use-case — an agent runtime with deep device integration (contacts,
location, camera, reminders, calendar, voice) — makes platform-native APIs
critical, not optional.

---

## Decision

Implement each platform **natively** in its primary language and UI framework.
Share only design assets, API contracts, and documentation between platforms.

---

## Rationale

**Device API access.** Every Phase 2 tool (location, contacts, reminders,
calendar, camera) maps directly to a first-party iOS framework (CoreLocation,
Contacts, EventKit, AVFoundation). Cross-platform bridges for these APIs add
abstraction layers that lag behind OS releases and complicate permission
handling.

**Performance.** Streaming token-by-token LLM output requires low-latency
rendering. SwiftUI's diffing and `@Observable` propagation is optimised for
this pattern. Cross-platform renderers add a bridge hop on every frame.

**Platform UX.** iOS users expect system font scaling, Dynamic Type, haptic
feedback, and VoiceOver behaviour that matches the OS. These are automatic in
SwiftUI and require substantial effort to replicate in cross-platform toolkits.

**Swift 6 concurrency.** The agent loop's actor model maps cleanly to Swift's
native concurrency system. Bridging this to a JS or Dart runtime would require
re-implementing the concurrency model or serialising every cross-boundary call.

**Bridge overhead.** React Native's JSI and Flutter's platform channels
introduce serialisation costs proportional to message frequency. Tool result
round-trips (which can be dozens per conversation turn) would be measurably
slower.

---

## Consequences

- The iOS codebase (Swift) and future Android codebase (Kotlin) are maintained
  independently.
- Feature parity between platforms requires duplicate implementation effort.
- Contributors to one platform do not need knowledge of the other.
- LLM provider API contracts, tool JSON schemas, and database schemas are
  documented in a platform-neutral format so both implementations can stay
  consistent.
