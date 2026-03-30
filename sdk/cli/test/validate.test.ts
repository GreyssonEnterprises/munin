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

import { describe, expect, it, afterEach } from "bun:test";
import { existsSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const TEST_DIR = join(import.meta.dir, "__test_validate__");

afterEach(() => {
  if (existsSync(TEST_DIR)) {
    rmSync(TEST_DIR, { recursive: true });
  }
});

describe("validate command", () => {
  it("validates a correct manifest via CLI", async () => {
    mkdirSync(TEST_DIR, { recursive: true });
    const manifest = {
      name: "valid_tool",
      version: "1.0.0",
      description: "A valid tool",
      parameters: { type: "object", properties: {} },
    };
    writeFileSync(join(TEST_DIR, "manifest.json"), JSON.stringify(manifest));

    const proc = Bun.spawnSync(
      ["bun", "run", join(import.meta.dir, "..", "src", "index.ts"), "validate", TEST_DIR],
      { stdout: "pipe", stderr: "pipe" },
    );

    const stdout = proc.stdout.toString();
    expect(stdout).toContain("valid");
  });

  it("reports errors for invalid manifest", async () => {
    mkdirSync(TEST_DIR, { recursive: true });
    const manifest = { name: "BAD" }; // Invalid: uppercase, missing required fields
    writeFileSync(join(TEST_DIR, "manifest.json"), JSON.stringify(manifest));

    const proc = Bun.spawnSync(
      ["bun", "run", join(import.meta.dir, "..", "src", "index.ts"), "validate", TEST_DIR],
      { stdout: "pipe", stderr: "pipe" },
    );

    expect(proc.exitCode).not.toBe(0);
    const stderr = proc.stderr.toString();
    expect(stderr).toContain("failed");
  });
});
