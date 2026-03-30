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
import { MuninTool } from "../src/tool.js";
import type { AgentContext, ToolManifest, ToolResult } from "../src/types.js";

class EchoTool extends MuninTool {
  readonly manifest: ToolManifest = {
    name: "echo_tool",
    version: "1.0.0",
    description: "Echoes input back",
    parameters: {
      type: "object",
      required: ["message"],
      properties: {
        message: { type: "string" },
        uppercase: { type: "boolean" },
      },
    },
  };

  async execute(
    args: Record<string, unknown>,
    _context: AgentContext,
  ): Promise<ToolResult> {
    const msg = args["message"] as string;
    const upper = args["uppercase"] as boolean | undefined;
    const output = upper ? msg.toUpperCase() : msg;
    return { success: true, data: JSON.stringify({ echo: output }) };
  }
}

describe("MuninTool", () => {
  const tool = new EchoTool();

  describe("validateArgs", () => {
    it("accepts valid arguments", () => {
      const result = tool.validateArgs({ message: "hello" });
      expect(result.valid).toBe(true);
      expect(result.errors).toHaveLength(0);
    });

    it("accepts valid arguments with optional fields", () => {
      const result = tool.validateArgs({ message: "hello", uppercase: true });
      expect(result.valid).toBe(true);
    });

    it("rejects missing required field", () => {
      const result = tool.validateArgs({});
      expect(result.valid).toBe(false);
      expect(result.errors.length).toBeGreaterThan(0);
      expect(result.errors[0]!.message).toContain("message");
    });

    it("rejects wrong type", () => {
      const result = tool.validateArgs({ message: 42 });
      expect(result.valid).toBe(false);
      expect(result.errors.length).toBeGreaterThan(0);
    });

    it("rejects null as args", () => {
      const result = tool.validateArgs(null as unknown as Record<string, unknown>);
      expect(result.valid).toBe(false);
    });

    it("allows extra properties beyond schema (additionalProperties defaults to true)", () => {
      const result = tool.validateArgs({ message: "hi", extra: "stuff" });
      expect(result.valid).toBe(true);
    });

    it("accepts empty string for required string field", () => {
      const result = tool.validateArgs({ message: "" });
      expect(result.valid).toBe(true);
    });

    it("rejects boolean for optional boolean as wrong type (string given)", () => {
      const result = tool.validateArgs({ message: "hi", uppercase: "yes" });
      expect(result.valid).toBe(false);
    });
  });

  describe("execute", () => {
    const mockCtx: AgentContext = {
      get: async () => null,
      set: async () => {},
      log: () => {},
      fetch: async () => new Response(""),
    };

    it("echoes input", async () => {
      const result = await tool.execute({ message: "hello" }, mockCtx);
      expect(result.success).toBe(true);
      expect(JSON.parse(result.data)).toEqual({ echo: "hello" });
    });

    it("uppercases when requested", async () => {
      const result = await tool.execute(
        { message: "hello", uppercase: true },
        mockCtx,
      );
      expect(result.success).toBe(true);
      expect(JSON.parse(result.data)).toEqual({ echo: "HELLO" });
    });
  });
});
