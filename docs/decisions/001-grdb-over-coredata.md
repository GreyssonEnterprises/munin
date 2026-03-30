# ADR 001 — GRDB.swift over Core Data

**Date:** 2026-03-21
**Status:** Accepted

---

## Context

Munin needs a persistent on-device store for conversations, messages,
providers, permissions, memory, and knowledge-graph data. The two standard
options for iOS SQLite access are Apple's Core Data (ORM + NSManagedObject) and
GRDB.swift (thin Swift wrapper over raw SQLite).

The team evaluated both against three requirements:

1. **Schema control** — relationship tables, indices, and migration scripts
   must be explicitly authored, not inferred.
2. **Swift 6 concurrency** — all database access must be safe under strict
   concurrency checking; no `NSManagedObject` thread constraints.
3. **Testability** — tests must be able to spin up an isolated, in-memory
   database without mocking infrastructure.

---

## Decision

Use **GRDB.swift** as the sole database layer.

---

## Rationale

| Concern | Core Data | GRDB.swift |
|---|---|---|
| Schema control | Inferred from model graph; migrations are fragile | Full SQL DDL; `DatabaseMigrator` with numbered steps |
| Swift 6 safety | `NSManagedObject` has no `Sendable` conformance | `DatabaseQueue` is `Sendable`; records are value types |
| In-memory testing | Requires persistent store coordinator swap | `DatabaseQueue()` (no path) is natively in-memory |
| SQL expressiveness | Limited; raw SQL requires `NSFetchRequest` hacks | Native SQL via query builder or raw strings |
| Binary size | Included in OS; zero overhead | ~500 KB added to binary |

GRDB's `DatabaseMigrator` lets each schema change live in a numbered, named
closure. Rollback is simply reverting to an earlier migration. Core Data's
lightweight migration can silently corrupt stores if model versions drift.

`AppDatabase.inMemory()` lets every test class get a fresh, fully migrated
database in a single call, with no shared state across tests.

---

## Consequences

- The project has one third-party dependency (GRDB.swift via SPM).
- All store implementations (`ConversationStore`, `MessageStore`, etc.) use
  GRDB's async `DatabaseQueue` API exclusively.
- Schema changes require a new numbered migration in
  `AppDatabase.registerMigrations(_:)`.
- Core Data tooling (NSFetchedResultsController, CloudKit sync) is unavailable.
  CloudKit sync, if added later, would require a custom sync layer.
