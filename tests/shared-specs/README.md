# Shared Cross-Platform Test Specifications

JSON test case files that validate both iOS and Android produce identical agent behavior.

## Spec Files

| File | Coverage | Test Cases |
|------|----------|------------|
| `calculator-spec.json` | Math ops, parentheses, division by zero, precedence | 22 |
| `agent-loop-spec.json` | Tool call detection, multi-round, max rounds, permissions | 10 |
| `memory-decay-spec.json` | Decay formula, type weights, vault bypass, half-life | 11 |
| `provider-spec.json` | SSE parsing, error handling, tool call formats | 12 |
| `content-filter-spec.json` | Block/flag patterns, sensitivity levels | 15 |
| `spending-guard-spec.json` | Cost calculation, limit enforcement, fallback pricing | 13 |

## Test Case Format

```json
{
  "test_name": "descriptive_snake_case_name",
  "description": "What this test validates",
  "input": { ... },
  "expected_output": "exact match" | { "key": "value" },
  "expected_output_contains": "substring match",
  "expected_output_approx": 3.14,
  "tolerance": 0.01,
  "platform": "both" | "ios" | "android"
}
```

## Platform Field

- `"both"` — Must pass on iOS AND Android with identical results
- `"ios"` — iOS-only test (feature not yet on Android)
- `"android"` — Android-only test (extended feature set)

## Test Runners

- **iOS**: `tests/runners/ios/SharedSpecRunner.swift` — XCTest-based runner
- **Android**: `tests/runners/android/SharedSpecRunner.kt` — JUnit-based runner

Both runners load specs from `tests/shared-specs/`, filter by platform, and validate results.
