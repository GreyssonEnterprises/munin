# Munin Tool SDK

Build custom tools for the [Munin](https://munin.dev) AI agent marketplace. Tools extend what Munin can do on your phone — weather, dictionaries, unit conversion, and anything you can imagine.

## Packages

| Package | Description |
|---------|-------------|
| [`@munin/tool-sdk`](./typescript/) | TypeScript SDK for building tools |
| [`@munin/cli`](./cli/) | CLI for scaffolding, validating, testing, and packaging tools |

## Quick Start

```bash
# Install the CLI
bun install -g @munin/cli

# Create a new tool
munin-tools init my_tool
cd my_tool
bun install

# Develop
# Edit src/index.ts and manifest.json

# Test
bun test

# Validate and package
munin-tools validate
munin-tools package
```

## Project Structure

```
sdk/
├── schema/           # JSON Schema for tool manifests
├── typescript/       # @munin/tool-sdk — base classes, types, testing utilities
├── cli/              # @munin/cli — developer tooling
├── examples/         # Complete working tools
│   ├── weather-tool/
│   ├── dictionary-tool/
│   └── unit-converter-tool/
└── docs/             # Documentation
```

## Documentation

- [Getting Started](./docs/getting-started.md)
- [Manifest Reference](./docs/manifest-reference.md)
- [API Reference](./docs/api-reference.md)
- [Examples](./docs/examples.md)

## How Tools Work

1. **Declare** your tool in `manifest.json` — name, parameters, permissions
2. **Implement** by extending `MuninTool` and writing an `execute()` method
3. **Test** with `MockAgentContext` and `bun test`
4. **Package** with `munin-tools package` for marketplace submission

The Munin app runs your tool in a sandbox. It receives validated arguments from the LLM and returns structured results. The `AgentContext` provides storage, logging, and network access within sandbox limits.

## License

The Tool SDK is licensed under MIT to minimize friction for third-party tool authors. The Munin core runtime is Apache 2.0 — see the [root LICENSE](../LICENSE) for details. Tools you build with this SDK are licensed independently by you.
