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

import type { AgentContext } from "../types.js";

/**
 * In-memory implementation of `AgentContext` for testing tools.
 *
 * Captures all storage operations and log messages so tests can assert
 * against tool behavior without a real device runtime.
 *
 * @example
 * ```ts
 * const ctx = new MockAgentContext();
 * const result = await myTool.execute({ query: "test" }, ctx);
 * expect(ctx.logs).toContain("Processing query");
 * expect(await ctx.get("cached_result")).toBe("42");
 * ```
 */
export class MockAgentContext implements AgentContext {
  /** In-memory key-value store. */
  private readonly store = new Map<string, string>();

  /** All log messages captured during execution. */
  readonly logs: string[] = [];

  /** All fetch calls recorded as `{ url, options }`. */
  readonly fetchCalls: Array<{ url: string; options?: RequestInit }> = [];

  /** Custom fetch handler. Override to simulate network responses. */
  fetchHandler: (
    url: string,
    options?: RequestInit,
  ) => Promise<Response> = async (url) => {
    return new Response(JSON.stringify({ error: "mock: no handler set" }), {
      status: 501,
      headers: { "Content-Type": "application/json" },
    });
  };

  async get(key: string): Promise<string | null> {
    return this.store.get(key) ?? null;
  }

  async set(key: string, value: string): Promise<void> {
    this.store.set(key, value);
  }

  log(message: string): void {
    this.logs.push(message);
  }

  async fetch(url: string, options?: RequestInit): Promise<Response> {
    this.fetchCalls.push({ url, options });
    return this.fetchHandler(url, options);
  }

  /** Reset all captured state (store, logs, fetch calls). */
  reset(): void {
    this.store.clear();
    this.logs.length = 0;
    this.fetchCalls.length = 0;
  }

  /** Seed the store with initial values for testing. */
  seed(entries: Record<string, string>): void {
    for (const [key, value] of Object.entries(entries)) {
      this.store.set(key, value);
    }
  }
}
