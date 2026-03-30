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

/** Conversion factor to a common base unit within each category. */
interface UnitDef {
  category: string;
  toBase: (v: number) => number;
  fromBase: (v: number) => number;
  formula: string;
}

const UNITS: Record<string, UnitDef> = {
  // Length (base: meters)
  m: { category: "length", toBase: (v) => v, fromBase: (v) => v, formula: "1 m" },
  km: { category: "length", toBase: (v) => v * 1000, fromBase: (v) => v / 1000, formula: "1 km = 1000 m" },
  mi: { category: "length", toBase: (v) => v * 1609.344, fromBase: (v) => v / 1609.344, formula: "1 mi = 1609.344 m" },
  ft: { category: "length", toBase: (v) => v * 0.3048, fromBase: (v) => v / 0.3048, formula: "1 ft = 0.3048 m" },
  in: { category: "length", toBase: (v) => v * 0.0254, fromBase: (v) => v / 0.0254, formula: "1 in = 0.0254 m" },
  cm: { category: "length", toBase: (v) => v * 0.01, fromBase: (v) => v / 0.01, formula: "1 cm = 0.01 m" },
  mm: { category: "length", toBase: (v) => v * 0.001, fromBase: (v) => v / 0.001, formula: "1 mm = 0.001 m" },
  yd: { category: "length", toBase: (v) => v * 0.9144, fromBase: (v) => v / 0.9144, formula: "1 yd = 0.9144 m" },

  // Weight (base: kilograms)
  kg: { category: "weight", toBase: (v) => v, fromBase: (v) => v, formula: "1 kg" },
  g: { category: "weight", toBase: (v) => v / 1000, fromBase: (v) => v * 1000, formula: "1 g = 0.001 kg" },
  lb: { category: "weight", toBase: (v) => v * 0.453592, fromBase: (v) => v / 0.453592, formula: "1 lb = 0.453592 kg" },
  oz: { category: "weight", toBase: (v) => v * 0.0283495, fromBase: (v) => v / 0.0283495, formula: "1 oz = 0.0283495 kg" },

  // Temperature (base: celsius)
  celsius: { category: "temperature", toBase: (v) => v, fromBase: (v) => v, formula: "C" },
  fahrenheit: { category: "temperature", toBase: (v) => (v - 32) * 5 / 9, fromBase: (v) => v * 9 / 5 + 32, formula: "F = C * 9/5 + 32" },
  kelvin: { category: "temperature", toBase: (v) => v - 273.15, fromBase: (v) => v + 273.15, formula: "K = C + 273.15" },

  // Volume (base: liters)
  l: { category: "volume", toBase: (v) => v, fromBase: (v) => v, formula: "1 L" },
  ml: { category: "volume", toBase: (v) => v / 1000, fromBase: (v) => v * 1000, formula: "1 mL = 0.001 L" },
  gal: { category: "volume", toBase: (v) => v * 3.78541, fromBase: (v) => v / 3.78541, formula: "1 gal = 3.78541 L" },
  qt: { category: "volume", toBase: (v) => v * 0.946353, fromBase: (v) => v / 0.946353, formula: "1 qt = 0.946353 L" },
  cup: { category: "volume", toBase: (v) => v * 0.236588, fromBase: (v) => v / 0.236588, formula: "1 cup = 0.236588 L" },
};

export class UnitConverterTool extends MuninTool {
  readonly manifest: ToolManifest = manifest as ToolManifest;

  async execute(
    args: Record<string, unknown>,
    context: AgentContext,
  ): Promise<ToolResult> {
    const value = args["value"] as number;
    const fromUnit = (args["from"] as string).toLowerCase();
    const toUnit = (args["to"] as string).toLowerCase();

    context.log(`Converting ${value} ${fromUnit} to ${toUnit}`);

    const from = UNITS[fromUnit];
    const to = UNITS[toUnit];

    if (!from) {
      return {
        success: false,
        data: "",
        error: `Unknown unit: "${fromUnit}". Supported: ${Object.keys(UNITS).join(", ")}`,
      };
    }

    if (!to) {
      return {
        success: false,
        data: "",
        error: `Unknown unit: "${toUnit}". Supported: ${Object.keys(UNITS).join(", ")}`,
      };
    }

    if (from.category !== to.category) {
      return {
        success: false,
        data: "",
        error: `Cannot convert between ${from.category} (${fromUnit}) and ${to.category} (${toUnit})`,
      };
    }

    const baseValue = from.toBase(value);
    const result = to.fromBase(baseValue);
    const rounded = Math.round(result * 1e6) / 1e6;

    return {
      success: true,
      data: JSON.stringify({
        result: rounded,
        formula: `${value} ${fromUnit} = ${rounded} ${toUnit}`,
      }),
    };
  }
}

export default new UnitConverterTool();
