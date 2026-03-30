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
import { resolve, join } from "node:path";
import Ajv from "ajv";
import addFormats from "ajv-formats";
import rawManifestSchema from "../../../schema/tool-manifest.schema.json";

const ajv = new Ajv({ allErrors: true, strict: false });
addFormats(ajv);
const { $schema: _s, $id: _i, ...schemaBody } = rawManifestSchema;
const validate = ajv.compile(schemaBody);

export async function validateCommand(path?: string): Promise<void> {
  const manifestPath = resolveManifestPath(path);

  if (!existsSync(manifestPath)) {
    console.error(`Error: manifest not found at ${manifestPath}`);
    process.exit(1);
  }

  const raw = readFileSync(manifestPath, "utf-8");

  let parsed: unknown;
  try {
    parsed = JSON.parse(raw);
  } catch {
    console.error(`Error: ${manifestPath} contains invalid JSON`);
    process.exit(1);
  }

  const valid = validate(parsed);

  if (valid) {
    const manifest = parsed as Record<string, unknown>;
    console.log(`\n  ✓ ${manifest["name"]}@${manifest["version"]} — manifest is valid\n`);
    return;
  }

  console.error(`\n  ✗ Manifest validation failed: ${manifestPath}\n`);

  for (const err of validate.errors ?? []) {
    const path = err.instancePath || "/";
    console.error(`    ${path}: ${err.message}`);
  }

  console.error("");
  process.exit(1);
}

function resolveManifestPath(input?: string): string {
  if (!input) {
    return resolve("manifest.json");
  }

  const resolved = resolve(input);

  // If the path is a directory, look for manifest.json inside it
  if (existsSync(resolved) && !resolved.endsWith(".json")) {
    return join(resolved, "manifest.json");
  }

  return resolved;
}
