# Security Policy

## Reporting a Vulnerability

**Please do not report security vulnerabilities through public GitHub issues.**

Instead, please report them using [GitHub's private vulnerability reporting](https://github.com/greysson-enterprises/munin/security/advisories/new).

You should receive an acknowledgment within 48 hours. We will work with you to understand the issue and coordinate a fix before any public disclosure.

## What to Report

- Authentication or authorization bypasses
- API key exposure or leakage paths
- Prompt injection vulnerabilities that bypass tool sandboxing
- Data exfiltration from on-device storage
- Memory or conversation data sent to unintended destinations
- Certificate pinning bypasses
- SQLite injection in memory or conversation queries
- Tool execution without proper permission checks

## What Not to Report

- Vulnerabilities in third-party LLM providers (report to them directly)
- Issues requiring physical access to an unlocked device
- Theoretical attacks with no proof of concept
- Social engineering attacks against end users

## Security Model

Munin's security architecture is documented in [`docs/SPEC.md`](../docs/SPEC.md) (Section 6). Key principles:

- **No servers**: All user data stays on-device. There is no backend to attack.
- **API keys in Keychain**: Stored using iOS Keychain / Android Keystore with biometric protection.
- **Tool sandboxing**: All tool arguments validated against JSON Schema before execution.
- **Certificate pinning**: SPKI pinning for known LLM provider endpoints.
- **Permission gating**: Device capabilities require explicit user permission via PermissionManager.
- **Zero telemetry**: No analytics, crash reporting, or tracking.

## Supported Versions

| Version | Supported |
|---------|-----------|
| 1.x     | Yes       |
| < 1.0   | No        |

## Disclosure Policy

We follow coordinated disclosure. We ask that you give us 90 days to address the issue before any public disclosure. We will credit reporters in release notes unless anonymity is requested.
