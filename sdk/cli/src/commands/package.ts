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

import { existsSync, readFileSync } from "node:fs";
import { resolve, join, basename } from "node:path";
import { spawnSync } from "node:child_process";
import Ajv from "ajv";
import addFormats from "ajv-formats";
import rawManifestSchema from "../../../schema/tool-manifest.schema.json";

const ajv = new Ajv({ allErrors: true, strict: false });
addFormats(ajv);
const { $schema: _s, $id: _i, ...schemaBody } = rawManifestSchema;
const validate = ajv.compile(schemaBody);

interface PackageOptions {
  output?: string;
}

export async function packageCommand(
  path?: string,
  options?: PackageOptions,
): Promise<void> {
  const toolDir = resolve(path ?? ".");
  const manifestPath = join(toolDir, "manifest.json");

  // Step 1: Check manifest exists
  if (!existsSync(manifestPath)) {
    console.error(`Error: manifest.json not found in ${toolDir}`);
    process.exit(1);
  }

  // Step 2: Validate manifest
  const raw = readFileSync(manifestPath, "utf-8");
  let manifest: Record<string, unknown>;
  try {
    manifest = JSON.parse(raw) as Record<string, unknown>;
  } catch {
    console.error("Error: manifest.json contains invalid JSON");
    process.exit(1);
  }

  const valid = validate(manifest);
  if (!valid) {
    console.error("Error: manifest.json is invalid:");
    for (const err of validate.errors ?? []) {
      console.error(`  ${err.instancePath || "/"}: ${err.message}`);
    }
    process.exit(1);
  }

  const name = manifest["name"] as string;
  const version = manifest["version"] as string;

  console.log(`\n  Packaging ${name}@${version}...`);

  // Step 3: Build
  console.log("  → Building...");
  const buildResult = spawnSync("bun", ["build", "src/index.ts", "--outdir", "dist", "--target", "node"], {
    cwd: toolDir,
    stdio: "pipe",
  });

  if (buildResult.status !== 0) {
    console.error("  ✗ Build failed");
    console.error(buildResult.stderr?.toString());
    process.exit(1);
  }

  // Step 4: Create archive
  const archiveName = options?.output ?? `${name}-${version}.munin-tool`;
  const archivePath = resolve(archiveName);

  // Create a zip containing manifest.json + dist/
  const zipResult = spawnSync(
    "zip",
    ["-r", archivePath, "manifest.json", "dist/"],
    { cwd: toolDir, stdio: "pipe" },
  );

  if (zipResult.status !== 0) {
    console.error("  ✗ Failed to create archive");
    console.error(zipResult.stderr?.toString());
    process.exit(1);
  }

  console.log(`  ✓ Created ${basename(archivePath)}`);
  console.log(`    ${archivePath}\n`);
}
