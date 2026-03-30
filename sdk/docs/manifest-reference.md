# Tool Manifest Reference

Every Munin tool must include a `manifest.json` file that declares its identity, capabilities, and requirements. The manifest is validated against `tool-manifest.schema.json`.

## Required Fields

### `name`
- **Type**: `string`
- **Pattern**: `^[a-z][a-z0-9_]{2,49}$`
- **Description**: Unique tool identifier. Lowercase letters, digits, and underscores only. Must start with a letter. 3–50 characters.

```json
{ "name": "weather_lookup" }
```

### `version`
- **Type**: `string`
- **Pattern**: `^\d+\.\d+\.\d+$`
- **Description**: Semantic version (major.minor.patch).

```json
{ "version": "1.0.0" }
```

### `description`
- **Type**: `string`
- **Max Length**: 500
- **Description**: Human-readable description. Shown to users in the marketplace and sent to the LLM for tool selection.

```json
{ "description": "Fetch current weather conditions for any city worldwide" }
```

### `parameters`
- **Type**: JSON Schema object
- **Description**: Defines the tool's input parameters using JSON Schema. This schema is sent to the LLM for function calling, so clear property descriptions help the AI use your tool correctly.

```json
{
  "parameters": {
    "type": "object",
    "required": ["location"],
    "properties": {
      "location": {
        "type": "string",
        "description": "City name or location"
      },
      "units": {
        "type": "string",
        "enum": ["celsius", "fahrenheit"],
        "default": "celsius"
      }
    }
  }
}
```

## Optional Fields

### `author`
- **Properties**: `name` (required), `email`, `url`

### `license`
- **Type**: `string`
- **Default**: `"MIT"`

### `permissions`
- **Type**: `string[]`
- **Values**: `location`, `contacts`, `calendar`, `reminders`, `camera`, `photoLibrary`, `microphone`, `network`
- **Description**: Device capabilities the tool requires. Users must approve each permission before the tool can access it.

### `returns`
- **Type**: JSON Schema object
- **Description**: Describes the tool's output shape. Not enforced at runtime but helps with documentation and code generation.

### `platforms`
- **Type**: `string[]`
- **Values**: `ios`, `android`
- **Default**: `["ios", "android"]`

### `minAppVersion`
- **Type**: `string`
- **Pattern**: `^\d+\.\d+\.\d+$`
- **Description**: Minimum Munin app version required to run this tool.

### `sandbox`
- **Properties**:
  - `network` (boolean, default `false`) — whether the tool needs outbound network access
  - `filesystem` (boolean, default `false`) — whether the tool needs filesystem access
  - `maxMemoryMB` (integer, default `50`, range 1–512) — maximum memory allocation

### `tags`
- **Type**: `string[]`
- **Max Items**: 10
- **Description**: Searchable tags for marketplace discovery.

### `homepage`
- **Type**: `string` (URI format)

### `repository`
- **Type**: `string` (URI format)

## Complete Example

```json
{
  "name": "weather_lookup",
  "version": "1.0.0",
  "description": "Fetch current weather conditions for any city worldwide",
  "author": {
    "name": "Jane Developer",
    "email": "jane@example.com",
    "url": "https://jane.dev"
  },
  "license": "MIT",
  "permissions": ["network"],
  "parameters": {
    "type": "object",
    "required": ["location"],
    "properties": {
      "location": { "type": "string", "description": "City name" },
      "units": { "type": "string", "enum": ["celsius", "fahrenheit"] }
    }
  },
  "returns": {
    "type": "object",
    "properties": {
      "temperature": { "type": "number" },
      "conditions": { "type": "string" }
    }
  },
  "platforms": ["ios", "android"],
  "minAppVersion": "1.0.0",
  "sandbox": {
    "network": true,
    "filesystem": false,
    "maxMemoryMB": 50
  },
  "tags": ["weather", "utility"],
  "homepage": "https://github.com/example/weather-tool",
  "repository": "https://github.com/example/weather-tool"
}
```
