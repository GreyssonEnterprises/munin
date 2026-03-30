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
import type {
  AgentContext,
  ToolManifest,
  ToolResult,
  ValidationResult,
} from "./types.js";

const ajv = new Ajv({ allErrors: true, strict: false });
addFormats(ajv);

/**
 * Base class for all Munin tools.
 *
 * Extend this class and implement `manifest` and `execute` to create a tool:
 *
 * ```ts
 * class MyTool extends MuninTool {
 *   readonly manifest = { name: "my_tool", version: "1.0.0", ... };
 *   async execute(args, ctx) { return { success: true, data: "hello" }; }
 * }
 * ```
 */
export abstract class MuninTool {
  /** The tool's manifest declaring its identity, parameters, and requirements. */
  abstract readonly manifest: ToolManifest;

  /**
   * Execute the tool with the given arguments.
   *
   * @param args - Validated input arguments matching `manifest.parameters`.
   * @param context - Runtime context for storage, logging, and network access.
   * @returns A `ToolResult` indicating success/failure and output data.
   */
  abstract execute(
    args: Record<string, unknown>,
    context: AgentContext,
  ): Promise<ToolResult>;

  /**
   * Validate arguments against the manifest's `parameters` JSON Schema.
   *
   * Call this before `execute` to catch invalid inputs early.
   */
  validateArgs(args: Record<string, unknown>): ValidationResult {
    const schema = this.manifest.parameters;
    const validate = ajv.compile(schema);
    const valid = validate(args);

    if (valid) {
      return { valid: true, errors: [] };
    }

    const errors = (validate.errors ?? []).map((err) => ({
      path: err.instancePath || "/",
      message: err.message ?? "Unknown validation error",
    }));

    return { valid: false, errors };
  }
}
