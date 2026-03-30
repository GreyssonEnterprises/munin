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

/**
 * @munin/tool-sdk — Build tools for the Munin AI agent marketplace.
 *
 * @example
 * ```ts
 * import { MuninTool } from "@munin/tool-sdk";
 * import type { AgentContext, ToolManifest, ToolResult } from "@munin/tool-sdk";
 *
 * class MyTool extends MuninTool {
 *   readonly manifest: ToolManifest = { ... };
 *   async execute(args: Record<string, unknown>, ctx: AgentContext): Promise<ToolResult> {
 *     return { success: true, data: JSON.stringify({ result: "hello" }) };
 *   }
 * }
 * ```
 *
 * @packageDocumentation
 */

export { MuninTool } from "./tool.js";
export { validateManifest, parseManifest } from "./manifest.js";
export type {
  AgentContext,
  DeviceCapability,
  Platform,
  SandboxConfig,
  ToolAuthor,
  ToolManifest,
  ToolResult,
  ValidationError,
  ValidationResult,
} from "./types.js";
