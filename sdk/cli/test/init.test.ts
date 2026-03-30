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
import { existsSync, rmSync } from "node:fs";
import { join } from "node:path";
import { initCommand } from "../src/commands/init.js";

const TEST_DIR = join(import.meta.dir, "__test_output__");

afterEach(() => {
  if (existsSync(TEST_DIR)) {
    rmSync(TEST_DIR, { recursive: true });
  }
});

describe("init command", () => {
  it("creates tool project structure", async () => {
    await initCommand("test_tool", { directory: join(TEST_DIR, "test_tool") });

    expect(existsSync(join(TEST_DIR, "test_tool", "manifest.json"))).toBe(true);
    expect(existsSync(join(TEST_DIR, "test_tool", "package.json"))).toBe(true);
    expect(existsSync(join(TEST_DIR, "test_tool", "tsconfig.json"))).toBe(true);
    expect(existsSync(join(TEST_DIR, "test_tool", "src", "index.ts"))).toBe(true);
    expect(existsSync(join(TEST_DIR, "test_tool", "test", "test_tool.test.ts"))).toBe(true);
  });

  it("generates valid manifest", async () => {
    await initCommand("my_tool", {
      directory: join(TEST_DIR, "my_tool"),
      description: "Test description",
      permissions: "network,location",
    });

    const manifest = await Bun.file(join(TEST_DIR, "my_tool", "manifest.json")).json();
    expect(manifest.name).toBe("my_tool");
    expect(manifest.description).toBe("Test description");
    expect(manifest.permissions).toEqual(["network", "location"]);
    expect(manifest.sandbox.network).toBe(true);
  });
});
