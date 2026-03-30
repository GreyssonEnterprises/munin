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

import Foundation

// MARK: - UnitConverterTool

/// Converts between common measurement units.
///
/// Supports temperature (celsius, fahrenheit, kelvin), length (meters, feet,
/// inches, km, miles), weight (kg, lbs, oz, g), and volume (liters, gallons,
/// cups, ml).
struct UnitConverterTool: ToolProvider, Sendable {

    let manifest = ToolManifest(
        name: "unit_converter",
        version: "1.0.0",
        description: "Convert between common measurement units (temperature, length, weight, volume)",
        author: ToolAuthor(name: "Munin", url: "https://heymunin.app"),
        license: "MIT",
        parameters: """
            {
                "type": "object",
                "properties": {
                    "value": { "type": "number", "description": "The numeric value to convert" },
                    "from": { "type": "string", "description": "Source unit (e.g. celsius, meters, kg, liters)" },
                    "to": { "type": "string", "description": "Target unit (e.g. fahrenheit, feet, lbs, gallons)" }
                },
                "required": ["value", "from", "to"],
                "additionalProperties": false
            }
            """,
        tags: ["converter", "units", "measurement", "math"]
    )

    func execute(arguments: [String: Any], context: ToolContext) async throws -> ToolOutput {
        guard let value = arguments["value"] as? Double,
              let from = arguments["from"] as? String,
              let to = arguments["to"] as? String else {
            return .failure("Missing required arguments: value (number), from (string), to (string)")
        }

        let fromLower = from.lowercased().trimmingCharacters(in: .whitespaces)
        let toLower = to.lowercased().trimmingCharacters(in: .whitespaces)

        guard let result = convert(value: value, from: fromLower, to: toLower) else {
            return .failure("Cannot convert from '\(from)' to '\(to)'. Supported units: celsius, fahrenheit, kelvin, meters, feet, inches, km, miles, kg, lbs, oz, g, liters, gallons, cups, ml")
        }

        let rounded = (result * 1_000_000).rounded() / 1_000_000
        context.log("Converted \(value) \(from) → \(rounded) \(to)")
        return .success("{\"result\": \(rounded), \"from\": \"\(from)\", \"to\": \"\(to)\"}")
    }

    // MARK: - Conversion Logic

    /// All conversions go through a canonical base unit per dimension,
    /// then convert to the target unit.
    private func convert(value: Double, from: String, to: String) -> Double? {
        // Temperature (special — not linear scaling).
        if let result = convertTemperature(value: value, from: from, to: to) {
            return result
        }

        // Linear conversions: convert to base unit, then to target.
        guard let fromFactor = conversionFactors[from],
              let toFactor = conversionFactors[to],
              fromFactor.dimension == toFactor.dimension else {
            return nil
        }

        let baseValue = value * fromFactor.toBase
        return baseValue / toFactor.toBase
    }

    private func convertTemperature(value: Double, from: String, to: String) -> Double? {
        let tempUnits: Set<String> = ["celsius", "c", "fahrenheit", "f", "kelvin", "k"]
        guard tempUnits.contains(from), tempUnits.contains(to) else { return nil }

        // Convert to Celsius first.
        let celsius: Double
        switch from {
        case "celsius", "c":      celsius = value
        case "fahrenheit", "f":   celsius = (value - 32) * 5 / 9
        case "kelvin", "k":       celsius = value - 273.15
        default:                  return nil
        }

        // Convert from Celsius to target.
        switch to {
        case "celsius", "c":      return celsius
        case "fahrenheit", "f":   return celsius * 9 / 5 + 32
        case "kelvin", "k":       return celsius + 273.15
        default:                  return nil
        }
    }

    /// Factor to convert from a unit to its dimension's base unit.
    private struct ConversionFactor {
        let dimension: String
        let toBase: Double
    }

    /// Conversion table: unit name → (dimension, multiplier to base unit).
    /// Base units: meters (length), kg (weight), liters (volume).
    private var conversionFactors: [String: ConversionFactor] {
        [
            // Length (base: meters)
            "meters": ConversionFactor(dimension: "length", toBase: 1),
            "m": ConversionFactor(dimension: "length", toBase: 1),
            "feet": ConversionFactor(dimension: "length", toBase: 0.3048),
            "ft": ConversionFactor(dimension: "length", toBase: 0.3048),
            "inches": ConversionFactor(dimension: "length", toBase: 0.0254),
            "in": ConversionFactor(dimension: "length", toBase: 0.0254),
            "km": ConversionFactor(dimension: "length", toBase: 1000),
            "kilometers": ConversionFactor(dimension: "length", toBase: 1000),
            "miles": ConversionFactor(dimension: "length", toBase: 1609.344),
            "mi": ConversionFactor(dimension: "length", toBase: 1609.344),
            "cm": ConversionFactor(dimension: "length", toBase: 0.01),
            "centimeters": ConversionFactor(dimension: "length", toBase: 0.01),
            "yards": ConversionFactor(dimension: "length", toBase: 0.9144),
            "yd": ConversionFactor(dimension: "length", toBase: 0.9144),

            // Weight (base: kg)
            "kg": ConversionFactor(dimension: "weight", toBase: 1),
            "kilograms": ConversionFactor(dimension: "weight", toBase: 1),
            "lbs": ConversionFactor(dimension: "weight", toBase: 0.453592),
            "pounds": ConversionFactor(dimension: "weight", toBase: 0.453592),
            "oz": ConversionFactor(dimension: "weight", toBase: 0.0283495),
            "ounces": ConversionFactor(dimension: "weight", toBase: 0.0283495),
            "g": ConversionFactor(dimension: "weight", toBase: 0.001),
            "grams": ConversionFactor(dimension: "weight", toBase: 0.001),
            "mg": ConversionFactor(dimension: "weight", toBase: 0.000001),
            "milligrams": ConversionFactor(dimension: "weight", toBase: 0.000001),

            // Volume (base: liters)
            "liters": ConversionFactor(dimension: "volume", toBase: 1),
            "l": ConversionFactor(dimension: "volume", toBase: 1),
            "gallons": ConversionFactor(dimension: "volume", toBase: 3.78541),
            "gal": ConversionFactor(dimension: "volume", toBase: 3.78541),
            "cups": ConversionFactor(dimension: "volume", toBase: 0.236588),
            "ml": ConversionFactor(dimension: "volume", toBase: 0.001),
            "milliliters": ConversionFactor(dimension: "volume", toBase: 0.001),
            "pints": ConversionFactor(dimension: "volume", toBase: 0.473176),
            "pt": ConversionFactor(dimension: "volume", toBase: 0.473176),
            "quarts": ConversionFactor(dimension: "volume", toBase: 0.946353),
            "qt": ConversionFactor(dimension: "volume", toBase: 0.946353),
        ]
    }
}
