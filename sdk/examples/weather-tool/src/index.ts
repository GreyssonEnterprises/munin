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

import { MuninTool } from "@munin/tool-sdk";
import type { AgentContext, ToolManifest, ToolResult } from "@munin/tool-sdk";
import manifest from "../manifest.json";

/** WMO weather code to human-readable description. */
const WMO_CODES: Record<number, string> = {
  0: "Clear sky",
  1: "Mainly clear",
  2: "Partly cloudy",
  3: "Overcast",
  45: "Foggy",
  48: "Depositing rime fog",
  51: "Light drizzle",
  53: "Moderate drizzle",
  55: "Dense drizzle",
  61: "Slight rain",
  63: "Moderate rain",
  65: "Heavy rain",
  71: "Slight snow",
  73: "Moderate snow",
  75: "Heavy snow",
  80: "Slight rain showers",
  81: "Moderate rain showers",
  82: "Violent rain showers",
  95: "Thunderstorm",
};

interface GeoResult {
  latitude: number;
  longitude: number;
  name: string;
}

interface WeatherData {
  temperature: number;
  conditions: string;
  humidity: number;
  wind_speed: number;
  location: string;
}

export class WeatherTool extends MuninTool {
  readonly manifest: ToolManifest = manifest as ToolManifest;

  async execute(
    args: Record<string, unknown>,
    context: AgentContext,
  ): Promise<ToolResult> {
    const location = args["location"] as string;
    const units = (args["units"] as string | undefined) ?? "celsius";

    context.log(`Looking up weather for: ${location}`);

    try {
      // Step 1: Geocode the location
      const geo = await this.geocode(location, context);
      if (!geo) {
        return {
          success: false,
          data: "",
          error: `Could not find location: ${location}`,
        };
      }

      // Step 2: Fetch weather
      const weather = await this.fetchWeather(geo, units, context);

      return {
        success: true,
        data: JSON.stringify(weather),
      };
    } catch (err) {
      return {
        success: false,
        data: "",
        error: `Weather lookup failed: ${err instanceof Error ? err.message : String(err)}`,
      };
    }
  }

  private async geocode(
    location: string,
    context: AgentContext,
  ): Promise<GeoResult | null> {
    const url = `https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(location)}&count=1`;
    const res = await context.fetch(url);
    const data = (await res.json()) as { results?: Array<{ latitude: number; longitude: number; name: string }> };

    const first = data.results?.[0];
    if (!first) return null;

    return {
      latitude: first.latitude,
      longitude: first.longitude,
      name: first.name,
    };
  }

  private async fetchWeather(
    geo: GeoResult,
    units: string,
    context: AgentContext,
  ): Promise<WeatherData> {
    const tempUnit = units === "fahrenheit" ? "fahrenheit" : "celsius";
    const windUnit = units === "fahrenheit" ? "mph" : "kmh";
    const url =
      `https://api.open-meteo.com/v1/forecast?latitude=${geo.latitude}&longitude=${geo.longitude}` +
      `&current=temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m` +
      `&temperature_unit=${tempUnit}&wind_speed_unit=${windUnit}`;

    const res = await context.fetch(url);
    const data = (await res.json()) as {
      current: {
        temperature_2m: number;
        relative_humidity_2m: number;
        weather_code: number;
        wind_speed_10m: number;
      };
    };

    const current = data.current;
    return {
      temperature: current.temperature_2m,
      conditions: WMO_CODES[current.weather_code] ?? "Unknown",
      humidity: current.relative_humidity_2m,
      wind_speed: current.wind_speed_10m,
      location: geo.name,
    };
  }
}

export default new WeatherTool();
