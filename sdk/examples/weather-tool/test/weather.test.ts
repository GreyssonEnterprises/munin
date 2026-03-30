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

describe("weather_lookup", () => {
  it("has valid manifest", () => {
    expect(tool.manifest.name).toBe("weather_lookup");
    expect(tool.manifest.permissions).toContain("network");
  });

  it("validates args correctly", () => {
    expect(tool.validateArgs({ location: "London" }).valid).toBe(true);
    expect(tool.validateArgs({ location: "NYC", units: "fahrenheit" }).valid).toBe(true);
    expect(tool.validateArgs({}).valid).toBe(false);
    expect(tool.validateArgs({ location: "NYC", units: "kelvin" }).valid).toBe(false);
  });

  it("fetches weather with mocked API", async () => {
    const ctx = new MockAgentContext();
    ctx.fetchHandler = async (url: string) => {
      if (url.includes("geocoding")) {
        return new Response(
          JSON.stringify({
            results: [{ latitude: 51.5, longitude: -0.12, name: "London" }],
          }),
        );
      }
      return new Response(
        JSON.stringify({
          current: {
            temperature_2m: 15.2,
            relative_humidity_2m: 72,
            weather_code: 2,
            wind_speed_10m: 12.5,
          },
        }),
      );
    };

    const result = await tool.execute({ location: "London" }, ctx);
    expect(result.success).toBe(true);

    const data = JSON.parse(result.data);
    expect(data.temperature).toBe(15.2);
    expect(data.conditions).toBe("Partly cloudy");
    expect(data.humidity).toBe(72);
    expect(data.location).toBe("London");
  });

  it("handles unknown location", async () => {
    const ctx = new MockAgentContext();
    ctx.fetchHandler = async () =>
      new Response(JSON.stringify({ results: [] }));

    const result = await tool.execute({ location: "Narnia" }, ctx);
    expect(result.success).toBe(false);
    expect(result.error).toContain("Could not find");
  });
});
