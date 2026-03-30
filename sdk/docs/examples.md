# Example Tools

The `examples/` directory contains three complete, working tools demonstrating different patterns.

## Weather Tool (`examples/weather-tool/`)

**What it does**: Fetches current weather conditions for any city using the Open-Meteo API.

**Key patterns**:
- Network access via `context.fetch()`
- Multi-step API calls (geocoding → weather)
- Error handling for unknown locations
- Unit support (celsius/fahrenheit)

**Permissions**: `network`

```typescript
// Simplified flow
const geo = await this.geocode(location, context);
const weather = await this.fetchWeather(geo, units, context);
return { success: true, data: JSON.stringify(weather) };
```

## Dictionary Tool (`examples/dictionary-tool/`)

**What it does**: Looks up word definitions using the Free Dictionary API.

**Key patterns**:
- HTTP status code handling (404 = word not found)
- Response transformation (API shape → clean output)
- Optional parameters (language)

**Permissions**: `network`

## Unit Converter Tool (`examples/unit-converter-tool/`)

**What it does**: Converts between common units (length, weight, temperature, volume).

**Key patterns**:
- Pure computation (no network, no permissions)
- Lookup tables with conversion functions
- Category validation (can't convert kg to km)
- Case-insensitive input handling

**Permissions**: none

This is a great template for tools that do local computation without needing device access.

## Running the Examples

```bash
cd examples/unit-converter-tool
bun install
bun test
```

Note: The weather and dictionary tools require `@munin/tool-sdk` to be linked or installed. From the SDK root:

```bash
cd typescript && bun install && bun link
cd ../examples/weather-tool && bun install && bun link @munin/tool-sdk
bun test
```
