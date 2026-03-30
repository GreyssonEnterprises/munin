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

/** Device capabilities a tool can request access to. */
export type DeviceCapability =
  | "location"
  | "contacts"
  | "calendar"
  | "reminders"
  | "camera"
  | "photoLibrary"
  | "microphone"
  | "network";

/** Supported platforms. */
export type Platform = "ios" | "android";

/** Sandbox resource limits for tool execution. */
export interface SandboxConfig {
  /** Whether the tool needs outbound network access. */
  network?: boolean;
  /** Whether the tool needs filesystem access. */
  filesystem?: boolean;
  /** Maximum memory allocation in MB (1–512, default 50). */
  maxMemoryMB?: number;
}

/** Tool author metadata. */
export interface ToolAuthor {
  name: string;
  email?: string;
  url?: string;
}

/**
 * Declares a tool's identity, capabilities, and requirements.
 *
 * This is the TypeScript representation of `tool-manifest.schema.json`.
 * Every Munin tool must provide a valid manifest.
 */
export interface ToolManifest {
  /** Unique identifier — lowercase, underscores, 3-50 chars. */
  name: string;
  /** Semantic version string (e.g. "1.0.0"). */
  version: string;
  /** Human-readable description (max 500 chars). Shown to users and LLM. */
  description: string;
  /** Tool author information. */
  author?: ToolAuthor;
  /** SPDX license identifier. Defaults to "MIT". */
  license?: string;
  /** Device capabilities this tool requires. */
  permissions?: DeviceCapability[];
  /** JSON Schema defining the tool's input parameters. */
  parameters: Record<string, unknown>;
  /** JSON Schema defining the tool's output shape. */
  returns?: Record<string, unknown>;
  /** Platforms this tool supports. Defaults to ["ios", "android"]. */
  platforms?: Platform[];
  /** Minimum Munin app version required. */
  minAppVersion?: string;
  /** Sandbox resource constraints. */
  sandbox?: SandboxConfig;
  /** Searchable tags for marketplace discovery. */
  tags?: string[];
  /** Tool homepage URL. */
  homepage?: string;
  /** Source repository URL. */
  repository?: string;
}

/**
 * Runtime context provided to tools during execution.
 *
 * The app injects a real implementation; during testing use `MockAgentContext`.
 */
export interface AgentContext {
  /** Retrieve a previously stored value by key. Returns null if not found. */
  get(key: string): Promise<string | null>;
  /** Store a key-value pair for later retrieval (persisted per-tool). */
  set(key: string, value: string): Promise<void>;
  /** Log a debug message (visible in developer console, not to end user). */
  log(message: string): void;
  /** Make an HTTP request. Only available when `sandbox.network` is true. */
  fetch(url: string, options?: RequestInit): Promise<Response>;
}

/** Result returned from tool execution. */
export interface ToolResult {
  /** Whether the tool executed successfully. */
  success: boolean;
  /** Result data as a string (typically JSON-serialized). */
  data: string;
  /** Human-readable error message when `success` is false. */
  error?: string;
}

/** Outcome of validating arguments against a JSON Schema. */
export interface ValidationResult {
  /** Whether all arguments pass schema validation. */
  valid: boolean;
  /** Validation error details, if any. */
  errors: ValidationError[];
}

/** A single schema validation error. */
export interface ValidationError {
  /** JSON pointer path to the invalid field (e.g. "/location"). */
  path: string;
  /** Human-readable error message. */
  message: string;
}
