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

import { resolve } from "node:path";
import { spawnSync } from "node:child_process";

export async function testCommand(path?: string): Promise<void> {
  const toolDir = resolve(path ?? ".");

  console.log(`\n  Running tests in ${toolDir}...\n`);

  const result = spawnSync("bun", ["test"], {
    cwd: toolDir,
    stdio: "inherit",
    env: { ...process.env },
  });

  if (result.status !== 0) {
    console.error("\n  ✗ Tests failed\n");
    process.exit(result.status ?? 1);
  }

  console.log("\n  ✓ All tests passed\n");
}
