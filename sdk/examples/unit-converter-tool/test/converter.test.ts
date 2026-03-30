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
import { MockAgentContext } from "@munin/tool-sdk/testing";
import tool from "../src/index.js";

describe("unit_converter", () => {
  const ctx = new MockAgentContext();

  it("has valid manifest", () => {
    expect(tool.manifest.name).toBe("unit_converter");
    expect(tool.manifest.permissions).toEqual([]);
  });

  it("validates args", () => {
    expect(tool.validateArgs({ value: 100, from: "km", to: "mi" }).valid).toBe(true);
    expect(tool.validateArgs({ value: "not a number", from: "km", to: "mi" }).valid).toBe(false);
    expect(tool.validateArgs({}).valid).toBe(false);
  });

  it("converts km to miles", async () => {
    const result = await tool.execute({ value: 100, from: "km", to: "mi" }, ctx);
    expect(result.success).toBe(true);
    const data = JSON.parse(result.data);
    expect(data.result).toBeCloseTo(62.1371, 3);
    expect(data.formula).toContain("km");
    expect(data.formula).toContain("mi");
  });

  it("converts fahrenheit to celsius", async () => {
    const result = await tool.execute({ value: 212, from: "fahrenheit", to: "celsius" }, ctx);
    expect(result.success).toBe(true);
    const data = JSON.parse(result.data);
    expect(data.result).toBeCloseTo(100, 3);
  });

  it("converts celsius to fahrenheit", async () => {
    const result = await tool.execute({ value: 0, from: "celsius", to: "fahrenheit" }, ctx);
    expect(result.success).toBe(true);
    const data = JSON.parse(result.data);
    expect(data.result).toBeCloseTo(32, 3);
  });

  it("converts pounds to kilograms", async () => {
    const result = await tool.execute({ value: 10, from: "lb", to: "kg" }, ctx);
    expect(result.success).toBe(true);
    const data = JSON.parse(result.data);
    expect(data.result).toBeCloseTo(4.53592, 3);
  });

  it("converts gallons to liters", async () => {
    const result = await tool.execute({ value: 1, from: "gal", to: "l" }, ctx);
    expect(result.success).toBe(true);
    const data = JSON.parse(result.data);
    expect(data.result).toBeCloseTo(3.78541, 3);
  });

  it("rejects unknown units", async () => {
    const result = await tool.execute({ value: 1, from: "parsec", to: "km" }, ctx);
    expect(result.success).toBe(false);
    expect(result.error).toContain("Unknown unit");
  });

  it("rejects cross-category conversion", async () => {
    const result = await tool.execute({ value: 1, from: "kg", to: "km" }, ctx);
    expect(result.success).toBe(false);
    expect(result.error).toContain("Cannot convert");
  });

  it("handles case insensitivity", async () => {
    const result = await tool.execute({ value: 100, from: "CM", to: "M" }, ctx);
    expect(result.success).toBe(true);
    const data = JSON.parse(result.data);
    expect(data.result).toBeCloseTo(1, 3);
  });
});
