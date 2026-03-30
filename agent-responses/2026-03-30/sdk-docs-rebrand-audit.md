# SDK + Docs Rebrand Audit — 2026-03-30

## Summary

Renamed all `solvi` / `Solvi` / `heysolvi` references to `munin` / `Munin` across the SDK, documentation, and top-level project files. Added Apache 2.0 license headers to all TypeScript files and the Kotlin test runner.

## Changes Made

### SDK TypeScript Source (.ts files)
- `SolviTool` -> `MuninTool` (class name, all usages)
- `@solvi/tool-sdk` -> `@munin/tool-sdk` (import paths)
- `@solvi/cli` -> `@munin/cli`
- `solvi-tools` -> `munin-tools` (CLI command name)
- `"Solvi"` -> `"Munin"` in string literals
- `heysolvi.app` -> `munin.dev`
- `.solvi-tool` -> `.munin-tool` (archive extension)
- Inline template strings in `init.ts` updated (INDEX_TEMPLATE, TEST_TEMPLATE)

### SDK Template Files (.tmpl)
- `sdk/cli/src/templates/tool-template/src/index.ts.tmpl`: all references updated

### SDK package.json Files
- `sdk/typescript/package.json`: name `@solvi/tool-sdk` -> `@munin/tool-sdk`, author, URLs, keywords
- `sdk/cli/package.json`: name `@solvi/cli` -> `@munin/cli`, bin `solvi-tools` -> `munin-tools`
- `sdk/examples/*/package.json`: names and dependencies updated
- `sdk/schema/tool-manifest.schema.json`: $id URL, title, description

### SDK manifest.json Files
- `sdk/examples/*/manifest.json`: author name "Solvi Examples" -> "Munin Examples"

### License Headers
- All 22 `.ts` files under `sdk/`: MIT header replaced with Apache 2.0
- `sdk/cli/src/templates/tool-template/src/index.ts.tmpl`: MIT -> Apache 2.0
- `sdk/cli/src/commands/init.ts`: inline template strings updated from MIT to Apache 2.0 (SPDX short form)
- `tests/runners/android/SharedSpecRunner.kt`: Apache 2.0 Kotlin-style header prepended

### Documentation Files Updated
- `README.md`, `CONTRIBUTING.md`, `PRIVACY.md` (top-level)
- `docs/TERMS.md`, `docs/APP_STORE.md`, `docs/SPEC.md`, `docs/ROADMAP.md`
- `docs/decisions/001-grdb-over-coredata.md`, `002-actors-over-classes.md`, `003-native-per-platform.md`, `004-single-dependency.md`
- `sdk/README.md`, `sdk/docs/getting-started.md`, `sdk/docs/api-reference.md`, `sdk/docs/manifest-reference.md`, `sdk/docs/examples.md`
- `tests/shared-specs/README.md`

### Test Runner
- `tests/runners/android/SharedSpecRunner.kt`: `app.heysolvi.android` -> `app.munin.android`, Apache 2.0 header added

### Skipped (per instructions)
- `docs/specs/evolving-soul.md` — ios-dev teammate handling
- `ios/` and `android/` directories — other teammates
- `design/icons/solvi-concept-*.png` — binary files, filenames only (no content to change)
- `agent-responses/` directory

## Verification

Final grep for `solvi|heysolvi` across `sdk/`, `docs/`, `tests/`, `design/`, `README.md`, `CONTRIBUTING.md`, `PRIVACY.md` (excluding node_modules, build, and evolving-soul.md): **0 matches**.

All `.ts` files confirmed to have `// Copyright 2026 Munin Contributors` as first line.

## Confidence Grades

| Category       | Grade  | Notes |
|---------------|--------|-------|
| Safety        | HIGH   | Only text replacements in tracked files; no destructive ops |
| Effectiveness | HIGH   | Zero remaining solvi references in scope; all headers replaced |
| Style Match   | HIGH   | Consistent naming conventions; Apache 2.0 format matches specification exactly |
