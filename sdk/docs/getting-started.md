# Getting Started with Munin Tool SDK

Build custom tools for the Munin AI agent marketplace. Tools extend what Munin can do on your phone — from weather lookups to unit conversions to anything you can imagine.

## Prerequisites

- [Bun](https://bun.sh) v1.1+ (runtime and package manager)
- TypeScript 5.5+

## Quick Start

### 1. Install the CLI

```bash
bun install -g @munin/cli
```

### 2. Scaffold a New Tool

```bash
munin-tools init my_awesome_tool
cd my_awesome_tool
bun install
```

This creates:

```
my_awesome_tool/
├── manifest.json      # Tool declaration (identity, permissions, parameters)
├── package.json
├── tsconfig.json
├── src/
│   └── index.ts       # Tool implementation
└── test/
    └── my_awesome_tool.test.ts
```

### 3. Implement Your Tool

Edit `src/index.ts`:

```typescript
import { MuninTool } from "@munin/tool-sdk";
import type { AgentContext, ToolManifest, ToolResult } from "@munin/tool-sdk";
import manifest from "../manifest.json";

export class MyAwesomeTool extends MuninTool {
  readonly manifest: ToolManifest = manifest as ToolManifest;

  async execute(
    args: Record<string, unknown>,
    context: AgentContext,
  ): Promise<ToolResult> {
    const input = args["input"] as string;
    context.log(`Processing: ${input}`);

    // Your tool logic here
    const result = input.toUpperCase();

    return {
      success: true,
      data: JSON.stringify({ result }),
    };
  }
}

export default new MyAwesomeTool();
```

### 4. Test Locally

```bash
bun test
```

### 5. Validate & Package

```bash
munin-tools validate
munin-tools package
```

This creates a `.munin-tool` archive ready for marketplace submission.

## What's Next?

- [Manifest Reference](./manifest-reference.md) — all manifest fields explained
- [API Reference](./api-reference.md) — SDK classes and interfaces
- [Examples](./examples.md) — complete working tools to learn from
