# Platform Feature Parity Matrix

> Implementation status of Munin features across iOS and Android.

Last updated: 2026-04-02

Legend: ✅ Implemented | ⚠️ Partial | ❌ Not implemented

---

## Core Agent

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Agent loop (LLM + tool execution cycle) | ✅ | ✅ | `AgentLoop` actor (iOS) / class (Android) |
| Streaming responses | ✅ | ✅ | `AsyncThrowingStream` / Kotlin `Flow` |
| Context manager | ✅ | ✅ | Token budget, history trimming |
| Context budget allocation | ✅ | ✅ | `ContextBudget` on both platforms |
| Conversation summarization | ✅ | ✅ | `ConversationSummarizer` + `SummaryStore`/`SummaryDao` |
| Memory decay scoring | ✅ | ✅ | `Memory+Decay` / `MemoryDecay` |
| Memory retriever protocol | ✅ | ✅ | `MemoryRetriever` protocol on both |
| Simple memory retriever | ✅ | ⚠️ | iOS has `SimpleMemoryRetriever`; Android has interface only |
| Memory formatter | ✅ | ✅ | `MemoryFormatter` on both |
| Error recovery | ✅ | ❌ | `ErrorRecovery.swift` — no Android equivalent |
| Stream parser | ✅ | ❌ | `StreamParser.swift` — Android parses inline |
| Post-conversation hooks | ✅ | ❌ | `PostConversationHook` typealias, iOS only |
| Check-in scheduler | ✅ | ✅ | `CheckInScheduler` on both |
| Schedule manager | ✅ | ✅ | `ScheduleManager` on both |

## Memory and Knowledge

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Memory store (SQLite) | ✅ | ✅ | GRDB `MemoryStore` / Room `MemoryDao` |
| Memory types (fact, preference, event, procedure) | ✅ | ✅ | `MemoryType` enum on both |
| Knowledge graph store | ✅ | ❌ | `KnowledgeGraphStore.swift` — no Android equivalent |
| Knowledge entities + relationships | ✅ | ❌ | `KnowledgeEntity`, `EntityRelationship` models |
| Entity evolution tracking | ✅ | ❌ | `EntityEvolutionEntry` model |
| Crystallized topics | ✅ | ❌ | `CrystalizedTopic` model + storage |
| Knowledge storage manager | ✅ | ❌ | `KnowledgeStorageManager` + provider protocol |
| Knowledge storage providers (iCloud, Dropbox, Google Drive) | ✅ | ❌ | Three cloud backends + local file |
| Personality profiles | ✅ | ❌ | `PersonalityProfile` model + `PersonalityProfileStore` |
| Conversation summaries | ✅ | ✅ | `ConversationSummary` model on both |

## LLM Providers

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Provider protocol / interface | ✅ | ✅ | `LLMProvider` on both |
| OpenAI provider | ✅ | ✅ | Full implementation |
| Anthropic provider | ✅ | ✅ | Full implementation |
| Google (Gemini) provider | ✅ | ❌ | `GoogleProvider.swift` — not yet ported |
| Provider type enum | ✅ | ✅ | Both define all 8 types; Android lacks Google impl |
| API key store (Keychain / Keystore) | ✅ | ✅ | `ApiKeyStore.kt` on Android |
| Certificate pinning | ✅ | ❌ | `PinnedSessionDelegate.swift` — no Android equivalent |
| Provider health tracking | ✅ | ⚠️ | iOS has `ProviderHealth` model + store; Android has entity only |
| Vision / multimodal support flag | ✅ | ⚠️ | Protocol-level on both; actual encoding iOS only |

## Model Routing

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Query classifier | ❌ | ✅ | `QueryClassifier.kt` — iOS routes differently |
| Model router | ❌ | ✅ | `ModelRouter.kt` with tier + complexity routing |
| Routing config | ❌ | ✅ | `RoutingConfig.kt` with BYOK + managed mappings |
| System prompt cache | ❌ | ✅ | `SystemPromptCacheManager.kt` |

## Tool System

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Tool protocol / interface | ✅ | ✅ | `AgentTool` on both |
| Tool registry | ✅ | ✅ | Actor (iOS) / class (Android) with rate limiting |
| Argument validation | ✅ | ✅ | JSON Schema validation |
| Rate limiter | ✅ | ✅ | Per-tool sliding window |
| Calculator tool | ✅ | ✅ | |
| Calendar tool | ✅ | ✅ | EventKit / CalendarContract |
| Camera tool | ✅ | ✅ | AVFoundation / CameraX |
| Contacts tool | ✅ | ✅ | CNContact / ContactsProvider |
| Location tool | ✅ | ✅ | CoreLocation / FusedLocationProvider |
| Reminders tool | ✅ | ✅ | EventKit / AlarmManager |
| Remember tool | ✅ | ✅ | Save facts to memory |
| Web search tool | ✅ | ✅ | |
| Image processor | ✅ | ✅ | Vision / ML Kit |
| Image store | ✅ | ✅ | |

## Tool Marketplace

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Marketplace manager | ✅ | ❌ | `MarketplaceManager.swift` |
| Tool manifest schema | ✅ | ❌ | `ToolManifest.swift` |
| Tool provider protocol | ✅ | ❌ | `ToolProvider` protocol |
| Tool context + storage | ✅ | ❌ | `ToolContext`, `ToolStorage` |
| Marketplace-to-AgentTool bridge | ✅ | ❌ | `MarketplaceTool.swift` |
| Installed tool store | ✅ | ❌ | `InstalledTool` + `InstalledToolStore` |
| Example marketplace tools | ✅ | ❌ | RandomNumber, TextTransform, UnitConverter |

## Voice Pipeline

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Speech recognizer protocol | ✅ | ⚠️ | iOS has `SpeechRecognizerProtocol`; Android has `SpeechRecognizerWrapper` |
| Live speech recognizer | ✅ | ✅ | Apple Speech / Android SpeechRecognizer |
| Speech synthesizer protocol | ✅ | ⚠️ | iOS has `SpeechSynthesizerProtocol`; Android has `SpeechSynthesizerWrapper` |
| Live speech synthesizer | ✅ | ✅ | AVSpeechSynthesizer / Android TTS |
| Voice session manager | ✅ | ✅ | Coordinates STT + LLM + TTS cycle |
| Hands-free session manager | ✅ | ✅ | Continuous listening mode |
| Audio session coordinator | ✅ | ❌ | `AudioSessionCoordinator.swift` (AVAudioSession) |
| Wake word detector | ✅ | ✅ | On-device detection |
| Voice error types | ✅ | ❌ | `VoiceError.swift` — Android uses generic exceptions |
| Hands-free foreground service | ❌ | ✅ | `HandsFreeService.kt` (Android foreground service) |

## Spending Guard

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Spending guard | ✅ | ✅ | Per-period cost limit enforcement |
| Model pricing table | ✅ | ✅ | `ModelPricing` on both |
| Usage record tracking | ✅ | ✅ | `UsageRecord` / `UsageRecordEntity` |
| Usage store (persistence) | ✅ | ✅ | `UsageStore` / `UsageDao` |

## Content Filtering

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Content filter protocol | ✅ | ⚠️ | iOS has formal `ContentFilter` protocol; Android has service |
| Content filter service (chaining) | ✅ | ✅ | `ContentFilterService` on both |
| Local keyword filter | ✅ | ✅ | `LocalContentFilter` on both |
| Provider safety filter | ✅ | ❌ | `ProviderSafetyFilter.swift` |
| Content report model | ✅ | ✅ | `ContentReport` / `ContentReportEntity` |
| Content report store | ✅ | ❌ | `ContentReportStore.swift` — Android has entity only |

## Permissions and Audit

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Permission manager | ✅ | ✅ | |
| Audit store | ✅ | ✅ | `AuditStore` / `AuditDao` |
| Audit entry model | ✅ | ✅ | `AuditEntry` / `AuditLogEntity` |
| Device capability detection | ✅ | ✅ | `DeviceCapability` on both |
| Permission status tracking | ✅ | ⚠️ | iOS has `PermissionStatus`, `PermissionRecord`, `PermissionStore` |
| System permission bridge | ✅ | ❌ | `SystemPermissionBridge.swift` |
| In-app preference tracking | ❌ | ✅ | `InAppPreference.kt` |

## Cloud Sync

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Cloud sync manager | ✅ | ❌ | `CloudSyncManager.swift` — Android has entity/tracker only |
| Sync change tracker | ✅ | ✅ | Track local changes for sync |
| Sync encryption | ✅ | ✅ | End-to-end encryption for sync payloads |
| Sync payload format | ✅ | ✅ | Shared JSON format |
| Sync status tracking | ✅ | ✅ | `SyncStatus` on both |
| Sync vector clock | ✅ | ✅ | Conflict resolution via vector clocks |

## Network and Offline

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Network monitor | ✅ | ✅ | NWPathMonitor / ConnectivityManager |
| Offline queue | ✅ | ✅ | Queue operations when offline |
| Tool result cache | ✅ | ✅ | Cache tool results for offline use |

## Storage Layer

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Database setup | ✅ | ✅ | GRDB / Room |
| Migrations | ✅ | ⚠️ | iOS has explicit `Migrations.swift`; Android uses Room auto-migration |
| Conversation store | ✅ | ✅ | |
| Message store | ✅ | ✅ | |
| Memory store | ✅ | ✅ | |
| Provider store | ✅ | ✅ | |
| Scheduled task store | ✅ | ✅ | |
| Data exporter (JSON) | ✅ | ✅ | Full data export |

## UI Layer

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Chat screen | ✅ | ✅ | SwiftUI / Compose |
| Conversation list | ✅ | ✅ | |
| Memory list + detail | ✅ | ✅ | Browse, edit, delete memories |
| Settings screen | ✅ | ✅ | |
| Provider setup | ✅ | ✅ | |
| Scheduled tasks | ✅ | ✅ | List + edit views |
| Voice input indicator | ✅ | ✅ | |
| Hands-free screen | ✅ | ✅ | |
| Voice settings | ❌ | ✅ | `VoiceSettingsScreen.kt` |
| Storage settings | ❌ | ✅ | `StorageSettingsScreen.kt` |
| Sync settings | ❌ | ✅ | `SyncSettingsScreen.kt` |
| Streaming text display | ✅ | ✅ | Token-by-token rendering |
| Tool status cards | ✅ | ✅ | Inline execution status |
| Cost indicator | ✅ | ✅ | Per-message cost display |
| Offline indicator bar | ✅ | ✅ | |
| Provider health card | ✅ | ✅ | |
| Content report dialog | ✅ | ✅ | |
| AI badge | ❌ | ✅ | `AIBadge.kt` |

## Logging and Errors

| Feature | iOS | Android | Notes |
|---|:---:|:---:|---|
| Structured logging | ✅ | ⚠️ | iOS has `Log.swift` (os.Logger); Android uses standard Logcat |
| App error types | ✅ | ❌ | `AppError.swift` — Android uses Kotlin exceptions |

---

## Summary by Area

| Area | iOS | Android |
|---|:---:|:---:|
| Core agent loop | ✅ | ✅ |
| Memory + knowledge graph | ✅ | ⚠️ |
| LLM providers | ✅ | ⚠️ |
| Model routing | ❌ | ✅ |
| Built-in tools | ✅ | ✅ |
| Tool marketplace | ✅ | ❌ |
| Voice pipeline | ✅ | ✅ |
| Spending guard | ✅ | ✅ |
| Content filtering | ✅ | ⚠️ |
| Permissions + audit | ✅ | ✅ |
| Cloud sync | ✅ | ⚠️ |
| Offline support | ✅ | ✅ |

### Key Gaps

**Android needs:**
- Google (Gemini) provider implementation
- Knowledge graph store and related models
- Personality profiles
- Tool marketplace SDK
- Post-conversation hooks
- Error recovery system
- Cloud sync manager (has primitives, not orchestrator)

**iOS needs:**
- Model routing system (query classifier, routing config)
- System prompt cache manager
- Voice settings, storage settings, sync settings screens
