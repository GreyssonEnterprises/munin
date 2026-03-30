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

import { describe, expect, it } from "bun:test";
import { MockAgentContext } from "../src/testing/mock-context.js";
import { TestRunner } from "../src/testing/test-runner.js";
import { MuninTool } from "../src/tool.js";
import type { AgentContext, ToolManifest, ToolResult } from "../src/types.js";

class AddTool extends MuninTool {
  readonly manifest: ToolManifest = {
    name: "add_tool",
    version: "1.0.0",
    description: "Adds two numbers",
    parameters: {
      type: "object",
      required: ["a", "b"],
      properties: {
        a: { type: "number" },
        b: { type: "number" },
      },
    },
  };

  async execute(
    args: Record<string, unknown>,
    context: AgentContext,
  ): Promise<ToolResult> {
    const a = args["a"] as number;
    const b = args["b"] as number;
    context.log(`Adding ${a} + ${b}`);
    return { success: true, data: JSON.stringify({ sum: a + b }) };
  }
}

describe("MockAgentContext", () => {
  it("stores and retrieves values", async () => {
    const ctx = new MockAgentContext();
    await ctx.set("key", "value");
    expect(await ctx.get("key")).toBe("value");
  });

  it("returns null for unknown keys", async () => {
    const ctx = new MockAgentContext();
    expect(await ctx.get("missing")).toBeNull();
  });

  it("captures log messages", () => {
    const ctx = new MockAgentContext();
    ctx.log("hello");
    ctx.log("world");
    expect(ctx.logs).toEqual(["hello", "world"]);
  });

  it("records fetch calls", async () => {
    const ctx = new MockAgentContext();
    await ctx.fetch("https://example.com", { method: "GET" });
    expect(ctx.fetchCalls).toHaveLength(1);
    expect(ctx.fetchCalls[0]!.url).toBe("https://example.com");
  });

  it("uses custom fetch handler", async () => {
    const ctx = new MockAgentContext();
    ctx.fetchHandler = async () =>
      new Response(JSON.stringify({ temp: 72 }), { status: 200 });
    const res = await ctx.fetch("https://api.weather.com");
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ temp: 72 });
  });

  it("resets state", async () => {
    const ctx = new MockAgentContext();
    await ctx.set("key", "val");
    ctx.log("msg");
    await ctx.fetch("https://example.com");
    ctx.reset();
    expect(await ctx.get("key")).toBeNull();
    expect(ctx.logs).toHaveLength(0);
    expect(ctx.fetchCalls).toHaveLength(0);
  });

  it("seeds initial values", async () => {
    const ctx = new MockAgentContext();
    ctx.seed({ a: "1", b: "2" });
    expect(await ctx.get("a")).toBe("1");
    expect(await ctx.get("b")).toBe("2");
  });
});

describe("TestRunner", () => {
  const runner = new TestRunner(new AddTool());

  it("runs passing test cases", async () => {
    const result = await runner.run([
      {
        name: "basic addition",
        args: { a: 2, b: 3 },
        expect: { success: true, dataContains: '"sum":5' },
      },
    ]);
    expect(result.passed).toBe(1);
    expect(result.failed).toBe(0);
  });

  it("detects failures", async () => {
    const result = await runner.run([
      {
        name: "wrong expectation",
        args: { a: 2, b: 3 },
        expect: { success: false },
      },
    ]);
    expect(result.passed).toBe(0);
    expect(result.failed).toBe(1);
  });

  it("validates args before execution", async () => {
    const result = await runner.run([
      {
        name: "invalid args",
        args: { a: "not a number", b: 3 },
        expect: { success: false },
      },
    ]);
    // The tool validates args — string instead of number should cause validation failure
    // which counts as a "pass" since we expected success=false
    expect(result.passed).toBe(1);
  });

  it("returns timing info", async () => {
    const result = await runner.run([
      {
        name: "timed",
        args: { a: 1, b: 1 },
        expect: { success: true },
      },
    ]);
    expect(result.results[0]!.durationMs).toBeGreaterThanOrEqual(0);
  });
});
