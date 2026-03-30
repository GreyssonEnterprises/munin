# API Reference

## `MuninTool` (abstract class)

Base class for all Munin tools. Extend this to create a tool.

### Properties

#### `manifest: ToolManifest` (abstract)
The tool's manifest declaring its identity, parameters, and requirements.

### Methods

#### `execute(args, context): Promise<ToolResult>` (abstract)
Execute the tool with validated arguments.

- **args**: `Record<string, unknown>` — input matching `manifest.parameters`
- **context**: `AgentContext` — runtime context for storage, logging, network
- **returns**: `ToolResult`

#### `validateArgs(args): ValidationResult`
Validate arguments against the manifest's parameters JSON Schema.

- **args**: `Record<string, unknown>` — arguments to validate
- **returns**: `ValidationResult` with `valid` boolean and `errors` array

## `AgentContext` (interface)

Runtime context injected by the Munin app. Use `MockAgentContext` for testing.

### Methods

| Method | Signature | Description |
|--------|-----------|-------------|
| `get` | `(key: string) => Promise<string \| null>` | Retrieve stored value |
| `set` | `(key: string, value: string) => Promise<void>` | Store a value |
| `log` | `(message: string) => void` | Debug log (not visible to user) |
| `fetch` | `(url: string, options?: RequestInit) => Promise<Response>` | HTTP request (requires `sandbox.network`) |

## `ToolResult` (interface)

| Field | Type | Description |
|-------|------|-------------|
| `success` | `boolean` | Whether execution succeeded |
| `data` | `string` | Result data (typically JSON) |
| `error` | `string?` | Error message when `success` is false |

## `ToolManifest` (interface)

TypeScript representation of the manifest schema. See [Manifest Reference](./manifest-reference.md).

## `ValidationResult` (interface)

| Field | Type | Description |
|-------|------|-------------|
| `valid` | `boolean` | Whether validation passed |
| `errors` | `ValidationError[]` | Error details |

## `ValidationError` (interface)

| Field | Type | Description |
|-------|------|-------------|
| `path` | `string` | JSON pointer to invalid field |
| `message` | `string` | Human-readable error |

## Testing Utilities

Import from `@munin/tool-sdk/testing`.

### `MockAgentContext`

In-memory `AgentContext` implementation for tests.

| Property/Method | Description |
|-----------------|-------------|
| `logs: string[]` | Captured log messages |
| `fetchCalls: Array<{url, options}>` | Recorded fetch calls |
| `fetchHandler` | Custom fetch response handler |
| `reset()` | Clear all state |
| `seed(entries)` | Pre-populate the store |

### `TestRunner`

Runs test cases against a tool.

```typescript
const runner = new TestRunner(myTool);
const results = await runner.run([
  {
    name: "test case name",
    args: { input: "value" },
    expect: { success: true, dataContains: "expected" },
  },
]);
```

### `ToolTestCase` (interface)

| Field | Type | Description |
|-------|------|-------------|
| `name` | `string` | Test name |
| `args` | `Record<string, unknown>` | Input arguments |
| `expect.success` | `boolean` | Expected success value |
| `expect.dataContains` | `string?` | Substring match on data |
| `expect.errorContains` | `string?` | Substring match on error |
| `seed` | `Record<string, string>?` | Initial store values |
| `fetchHandler` | `Function?` | Custom fetch for this case |

## Manifest Utilities

### `validateManifest(manifest): ValidationResult`
Validate a manifest object against the JSON Schema.

### `parseManifest(json): ToolManifest`
Parse and validate a JSON string. Throws on invalid input.
