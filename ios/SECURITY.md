# Munin — Security Model

This document describes the security architecture of Munin as of Phase 5.

---

## 1. Data Storage

### On-Device Only
All user data — conversations, messages, memories, knowledge graph entries — is stored
exclusively on the user's device in a SQLite database managed by GRDB.swift. No data
is sent to Munin servers because **there are no Munin servers**.

### API Key Storage
API keys (OpenAI, Anthropic) are stored in the iOS Keychain using
`kSecClassGenericPassword` under the service identifier `com.pocketagent.keys`.

- Keys saved with `biometricProtected: true` use
  `SecAccessControlCreateWithFlags(.biometryCurrentSet)`, requiring Face ID or Touch ID
  and invalidating the item if the enrolled biometrics change.
- Keys saved without biometric protection are accessible whenever the device is unlocked
  (`kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly`).
- The `buildAgentLoop()` path loads keys with a localised `prompt` string so the
  system can present a biometric prompt when the item requires authentication.

### SQLite Encryption
SQLite encryption is **deferred to post-1.0**. The database file is protected by iOS
Data Protection (`NSFileProtectionCompleteUntilFirstUserAuthentication` by default
for files created within the app's container). This is a known limitation and is
tracked for a future release. The mitigation is that the device must be unlocked for
the database to be accessible.

---

## 2. Network Security

### Certificate Pinning
All requests to the LLM provider APIs are sent over a pinned `URLSession`:

| Host                 | Pins         |
|----------------------|--------------|
| `api.openai.com`     | primary + backup |
| `api.anthropic.com`  | primary + backup |

Pinning is implemented in `PinnedSessionDelegate` using the SPKI (SubjectPublicKeyInfo)
SHA-256 hash approach, which survives certificate renewal as long as the public key is
retained. Two hashes per host allow zero-downtime key rotation: when the primary pin
fails but the backup matches, a warning is logged so the primary can be updated.

Requests to custom base URLs (user-configured proxy endpoints) bypass pinning and fall
through to default system trust evaluation.

> **Action required before release**: Replace the placeholder SPKI hashes in
> `PinnedSessionDelegate.defaultPins` with real SHA-256 hashes obtained from each host.

### TLS
`URLSession` enforces TLS 1.2+ by default on iOS. No TLS downgrade is permitted.

### No Analytics / Telemetry
Zero network calls are made to any Munin infrastructure. There is no crash
reporting, usage analytics, or event logging to external services.

---

## 3. Permission Model

Device capabilities (location, contacts, reminders, calendar, camera, photo library)
are gated through a capability-based permission system:

1. **PermissionManager** is the single gate between tool calls and system APIs.
2. Each capability must be explicitly granted before a tool can use it.
3. Every grant, denial, and usage is recorded in an append-only `AuditStore` (SQLite).
4. Permissions are requested on-demand, not at app launch (minimising over-requesting).
5. The audit log is surfaced in Settings → Privacy → Audit Log.

### Principle of Least Privilege
No permissions are declared in `Info.plist` unless the corresponding tool is active.
Each tool checks `PermissionManager` before accessing system APIs; the manager
throws if the capability is not granted.

---

## 4. Tool Sandboxing

### Argument Validation
Every tool call is validated against the tool's JSON Schema before execution using
`ArgumentValidator`. Validation enforces:
- Correct JSON syntax
- Required field presence
- Type constraints (string, number, integer, boolean, object, array)
- Enum membership where specified
- No unknown keys when `additionalProperties: false`

Validation errors are returned as descriptive strings to the LLM for graceful recovery
rather than crashing the agent loop.

### Rate Limiting
`ToolRegistry` enforces a sliding-window rate limit on every tool:

| Tool category     | Limit           |
|-------------------|-----------------|
| Generic tools     | 20 calls / 60 s |
| Network tools (`web_search`) | 5 calls / 60 s |

Rate-limit errors are returned as strings to the LLM so it can inform the user and
back off gracefully.

---

## 5. What Munin Does NOT Do

- **No server-side storage**: User data never leaves the device through Munin channels.
- **No telemetry or crash reporting**: No background network calls.
- **No advertising identifiers**: IDFA / IDFV are never accessed.
- **No cross-device sync via Munin**: CloudKit sync is not implemented (future work).
- **No automatic updates of pins**: `updatePins(_:for:)` exists for future remote
  pin rotation but is not currently called.
- **No SQLite encryption** (deferred to post-1.0 — see §1 above).

---

## 6. Responsible Disclosure

If you discover a security vulnerability in Munin, please open a GitHub issue
tagged **security** or contact the maintainers directly. Do not publicly disclose
vulnerabilities until a fix has been coordinated.

---

*Last updated: 2026-03-21 — Phase 5 security hardening*
