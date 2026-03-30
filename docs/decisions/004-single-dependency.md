# ADR 004 — Single Third-Party Dependency (GRDB.swift)

**Date:** 2026-03-21
**Status:** Accepted

---

## Context

Every third-party library added to an iOS app increases:

- **Binary size** — frameworks are statically linked into the app bundle.
- **Supply-chain risk** — a compromised or abandoned package becomes a direct
  vulnerability or maintenance burden.
- **Build time** — SPM resolves and compiles all transitive dependencies.
- **Update friction** — major-version bumps from any dependency can block
  Xcode or Swift upgrades.

At project inception the team catalogued the full set of capabilities the app
would need: networking, JSON parsing, database persistence, dependency
injection, reactive state, and image processing.

---

## Decision

Limit third-party Swift Package dependencies to **one** library: GRDB.swift.
All other capabilities are implemented using Apple frameworks or custom code.

---

## Rationale

| Capability | Popular library | Decision | Rationale |
|---|---|---|---|
| Networking | Alamofire | **URLSession** | URLSession + async/await covers all requirements |
| JSON | SwiftyJSON | **Codable** | Built into Swift stdlib |
| Reactive state | Combine / RxSwift | **@Observable** | iOS 17+ `@Observable` macro is sufficient |
| DI container | Swinject | **Environment + init injection** | Simple dependency graph; no container needed |
| Image processing | SDWebImage | **ImageIO / AVFoundation** | Camera pipeline uses first-party APIs |
| Database | Core Data | **GRDB.swift** | See ADR-001 |

GRDB is the only dependency because it solves a genuine gap: SQLite access
with value-type records, Swift 6 `Sendable` compliance, and an in-memory
testing mode. No Apple-provided framework offers an equivalent combination.

**Supply-chain posture.** GRDB.swift is maintained by a single author with a
decade of continuous development, has no transitive dependencies of its own,
and the full source is auditable in one pass. The risk profile is as low as any
third-party library can be.

**Binary size.** GRDB adds approximately 500 KB to the release binary. With
no other third-party frameworks, the total app size remains well under the
cellular download limit.

---

## Consequences

- Networking code uses URLSession directly; no request-building DSL is
  available. Provider implementations (`OpenAIProvider`, `AnthropicProvider`)
  build `URLRequest` objects by hand.
- UI data binding uses `@Observable` and SwiftUI's built-in mechanisms;
  Combine publishers are used only where Apple's own frameworks emit them.
- Future contributors must not add SPM dependencies without a corresponding
  ADR justifying the exception and documenting the supply-chain assessment.
