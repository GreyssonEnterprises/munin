// Copyright 2026 Munin Contributors
// SPDX-License-Identifier: Apache-2.0
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import { describe, expect, it } from "bun:test";
import { parseManifest, validateManifest } from "../src/manifest.js";

const validManifest = {
  name: "test_tool",
  version: "1.0.0",
  description: "A test tool",
  parameters: {
    type: "object",
    properties: {
      input: { type: "string" },
    },
  },
};

describe("validateManifest", () => {
  it("accepts a valid manifest", () => {
    const result = validateManifest(validManifest);
    expect(result.valid).toBe(true);
    expect(result.errors).toHaveLength(0);
  });

  it("accepts a fully-populated manifest", () => {
    const full = {
      ...validManifest,
      author: { name: "Test Author", email: "test@example.com" },
      license: "MIT",
      permissions: ["network", "location"],
      returns: { type: "object" },
      platforms: ["ios"],
      minAppVersion: "1.0.0",
      sandbox: { network: true, filesystem: false, maxMemoryMB: 100 },
      tags: ["utility", "test"],
      homepage: "https://example.com",
      repository: "https://github.com/example/test",
    };
    const result = validateManifest(full);
    expect(result.valid).toBe(true);
  });

  it("rejects missing required fields", () => {
    const result = validateManifest({});
    expect(result.valid).toBe(false);
    expect(result.errors.length).toBeGreaterThan(0);
  });

  it("rejects invalid name pattern", () => {
    const result = validateManifest({
      ...validManifest,
      name: "Invalid-Name",
    });
    expect(result.valid).toBe(false);
    expect(result.errors.some((e) => e.path === "/name")).toBe(true);
  });

  it("rejects name too short", () => {
    const result = validateManifest({ ...validManifest, name: "ab" });
    expect(result.valid).toBe(false);
  });

  it("rejects invalid version format", () => {
    const result = validateManifest({ ...validManifest, version: "1.0" });
    expect(result.valid).toBe(false);
  });

  it("rejects description over 500 chars", () => {
    const result = validateManifest({
      ...validManifest,
      description: "x".repeat(501),
    });
    expect(result.valid).toBe(false);
  });

  it("rejects invalid permission", () => {
    const result = validateManifest({
      ...validManifest,
      permissions: ["teleport"],
    });
    expect(result.valid).toBe(false);
  });

  it("rejects invalid platform", () => {
    const result = validateManifest({
      ...validManifest,
      platforms: ["windows"],
    });
    expect(result.valid).toBe(false);
  });

  it("rejects additional properties", () => {
    const result = validateManifest({
      ...validManifest,
      unknownField: "nope",
    });
    expect(result.valid).toBe(false);
  });

  it("accepts name at minimum length (3 chars)", () => {
    const result = validateManifest({ ...validManifest, name: "abc" });
    expect(result.valid).toBe(true);
  });

  it("accepts name at maximum length (50 chars)", () => {
    const result = validateManifest({
      ...validManifest,
      name: "a" + "b".repeat(49),
    });
    expect(result.valid).toBe(true);
  });

  it("rejects name over 50 chars", () => {
    const result = validateManifest({
      ...validManifest,
      name: "a" + "b".repeat(50),
    });
    expect(result.valid).toBe(false);
  });

  it("rejects name starting with a digit", () => {
    const result = validateManifest({ ...validManifest, name: "1tool" });
    expect(result.valid).toBe(false);
  });

  it("rejects name with hyphens", () => {
    const result = validateManifest({ ...validManifest, name: "my-tool" });
    expect(result.valid).toBe(false);
  });

  it("rejects duplicate permissions", () => {
    const result = validateManifest({
      ...validManifest,
      permissions: ["network", "network"],
    });
    expect(result.valid).toBe(false);
  });

  it("rejects sandbox maxMemoryMB below minimum", () => {
    const result = validateManifest({
      ...validManifest,
      sandbox: { maxMemoryMB: 0 },
    });
    expect(result.valid).toBe(false);
  });

  it("rejects sandbox maxMemoryMB above maximum", () => {
    const result = validateManifest({
      ...validManifest,
      sandbox: { maxMemoryMB: 1024 },
    });
    expect(result.valid).toBe(false);
  });

  it("accepts sandbox at boundary values", () => {
    const result = validateManifest({
      ...validManifest,
      sandbox: { maxMemoryMB: 1 },
    });
    expect(result.valid).toBe(true);
    const result2 = validateManifest({
      ...validManifest,
      sandbox: { maxMemoryMB: 512 },
    });
    expect(result2.valid).toBe(true);
  });

  it("rejects more than 10 tags", () => {
    const result = validateManifest({
      ...validManifest,
      tags: Array.from({ length: 11 }, (_, i) => `tag${i}`),
    });
    expect(result.valid).toBe(false);
  });

  it("rejects tag exceeding 30 chars", () => {
    const result = validateManifest({
      ...validManifest,
      tags: ["a".repeat(31)],
    });
    expect(result.valid).toBe(false);
  });

  it("rejects duplicate tags", () => {
    const result = validateManifest({
      ...validManifest,
      tags: ["same", "same"],
    });
    expect(result.valid).toBe(false);
  });

  it("rejects invalid minAppVersion format", () => {
    const result = validateManifest({
      ...validManifest,
      minAppVersion: "1.0",
    });
    expect(result.valid).toBe(false);
  });

  it("rejects duplicate platforms", () => {
    const result = validateManifest({
      ...validManifest,
      platforms: ["ios", "ios"],
    });
    expect(result.valid).toBe(false);
  });

  it("accepts empty permissions array", () => {
    const result = validateManifest({
      ...validManifest,
      permissions: [],
    });
    expect(result.valid).toBe(true);
  });

  it("rejects sandbox with additional properties", () => {
    const result = validateManifest({
      ...validManifest,
      sandbox: { network: true, gpu: true },
    });
    expect(result.valid).toBe(false);
  });
});

describe("parseManifest", () => {
  it("parses valid JSON manifest", () => {
    const manifest = parseManifest(JSON.stringify(validManifest));
    expect(manifest.name).toBe("test_tool");
    expect(manifest.version).toBe("1.0.0");
  });

  it("throws on invalid JSON", () => {
    expect(() => parseManifest("not json")).toThrow("Invalid JSON");
  });

  it("throws on non-object JSON", () => {
    expect(() => parseManifest('"string"')).toThrow("must be a JSON object");
  });

  it("throws on invalid manifest with details", () => {
    expect(() => parseManifest(JSON.stringify({ name: "bad" }))).toThrow(
      "Invalid manifest",
    );
  });

  it("throws on array JSON", () => {
    expect(() => parseManifest("[]")).toThrow("must be a JSON object");
  });

  it("throws on null JSON", () => {
    expect(() => parseManifest("null")).toThrow("must be a JSON object");
  });

  it("throws on number JSON", () => {
    expect(() => parseManifest("42")).toThrow("must be a JSON object");
  });

  it("throws on empty string", () => {
    expect(() => parseManifest("")).toThrow("Invalid JSON");
  });

  it("preserves all fields when parsing valid manifest", () => {
    const full = {
      ...validManifest,
      author: { name: "Author" },
      permissions: ["network"],
      tags: ["test"],
    };
    const manifest = parseManifest(JSON.stringify(full));
    expect(manifest.author?.name).toBe("Author");
    expect(manifest.permissions).toEqual(["network"]);
    expect(manifest.tags).toEqual(["test"]);
  });
});
