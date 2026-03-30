# Munin

**An open-source mobile agent runtime — AI assistant for everyone, no computer required.**

Munin is a native mobile app that brings extensible AI agent capabilities to the billions of people whose primary (or only) computer is their phone. Not a chat wrapper — a real agent runtime with tools, memory, and extensibility.

## Why

- **4+ billion** people access the internet primarily through smartphones
- Current mobile AI apps are chat wrappers — no tools, no extensibility, no local memory
- The LLM is already in the cloud — the phone just needs to be a capable orchestrator
- Phones have capabilities desktops don't: camera, GPS, contacts, calendar, health sensors, NFC, voice

## What It Is

- **Agent loop** running natively on your phone
- **Tool registry** with phone-native tools (camera OCR, contacts, calendar, location, web search, reminders)
- **Persistent memory** stored locally on-device (SQLite)
- **Bring Your Own Key** — use any LLM provider (OpenAI, Anthropic, Google, Ollama, etc.)
- **Extensible** — add custom tools and integrations
- **Offline-capable** — memory, context, and cached tools work without connectivity
- **Low-bandwidth mode** — minimizes token usage on metered data

## What It Isn't

- Not a chat wrapper around an LLM API
- Not a thin client that requires a server
- Not aimed at developers — designed for everyone
- Not locked to a single AI provider

## Status

`agent-os/product/roadmap.md` is the **primary roadmap and status document**. If this README, `CLAUDE.md`, and the roadmap ever disagree, the roadmap wins.

### Current Snapshot

- **Foundation is complete** and the project has moved well beyond pure architecture/spec work.
- **Phases 1-3 are fully specced** in `agent-os/specs/`, and the roadmap also carries the ideation/audit backlog.
- **Verified shipped items called out in the roadmap** include:
  - Semantic Crystallization
  - Cloud Sync
  - Tool Marketplace
  - Tool SDK & Documentation
  - AppError-based error handling
  - Provider Health & Fallback runtime wiring
- **What remains is mostly roadmap reconciliation, premium/productization work, and audit/hardening backlog**, as tracked in `agent-os/product/roadmap.md`.

## License

TBD (likely AGPLv3 with a CLA for dual licensing — see [SPEC.md](docs/SPEC.md) for monetization strategy)
