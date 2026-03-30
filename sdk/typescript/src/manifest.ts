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

import Ajv from "ajv";
import addFormats from "ajv-formats";
import type { ToolManifest, ValidationResult } from "./types.js";
import rawManifestSchema from "../../schema/tool-manifest.schema.json";

const ajv = new Ajv({ allErrors: true, strict: false });
addFormats(ajv);

// Strip $schema and $id so Ajv doesn't try to fetch meta-schemas
const { $schema: _s, $id: _i, ...schemaBody } = rawManifestSchema;
const validateManifestSchema = ajv.compile(schemaBody);

/**
 * Validate a manifest object against the Munin tool manifest JSON Schema.
 *
 * @param manifest - The manifest object to validate.
 * @returns A `ValidationResult` with `valid` and detailed `errors`.
 */
export function validateManifest(
  manifest: Record<string, unknown>,
): ValidationResult {
  const valid = validateManifestSchema(manifest);

  if (valid) {
    return { valid: true, errors: [] };
  }

  const errors = (validateManifestSchema.errors ?? []).map((err) => ({
    path: err.instancePath || "/",
    message: err.message ?? "Unknown validation error",
  }));

  return { valid: false, errors };
}

/**
 * Parse a JSON string into a ToolManifest, validating against the schema.
 *
 * @param json - Raw JSON string of a tool manifest.
 * @returns The parsed manifest.
 * @throws {Error} If the JSON is malformed or fails schema validation.
 */
export function parseManifest(json: string): ToolManifest {
  let parsed: unknown;
  try {
    parsed = JSON.parse(json);
  } catch {
    throw new Error("Invalid JSON: failed to parse manifest");
  }

  if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) {
    throw new Error("Manifest must be a JSON object");
  }

  const result = validateManifest(parsed as Record<string, unknown>);
  if (!result.valid) {
    const messages = result.errors
      .map((e) => `  ${e.path}: ${e.message}`)
      .join("\n");
    throw new Error(`Invalid manifest:\n${messages}`);
  }

  return parsed as ToolManifest;
}
