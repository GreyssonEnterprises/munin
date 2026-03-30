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

// MARK: - RandomNumberTool

/// Generates random numbers within a specified range.
///
/// Supports integer and floating-point generation, with optional count
/// for generating multiple random numbers at once.
struct RandomNumberTool: ToolProvider, Sendable {

    let manifest = ToolManifest(
        name: "random_number",
        version: "1.0.0",
        description: "Generate random numbers within a range. Supports integers and decimals, single or multiple values.",
        author: ToolAuthor(name: "Munin", url: "https://heymunin.app"),
        license: "MIT",
        parameters: """
            {
                "type": "object",
                "properties": {
                    "min": { "type": "number", "description": "Minimum value (inclusive). Default: 1" },
                    "max": { "type": "number", "description": "Maximum value (inclusive). Default: 100" },
                    "count": { "type": "integer", "description": "How many random numbers to generate (1-100). Default: 1" },
                    "integer": { "type": "boolean", "description": "If true, generate whole numbers only. Default: true" }
                },
                "additionalProperties": false
            }
            """,
        tags: ["random", "number", "dice", "generator"]
    )

    func execute(arguments: [String: Any], context: ToolContext) async throws -> ToolOutput {
        let min = (arguments["min"] as? Double) ?? 1
        let max = (arguments["max"] as? Double) ?? 100
        let count = Swift.min(Swift.max((arguments["count"] as? Int) ?? 1, 1), 100)
        let integer = (arguments["integer"] as? Bool) ?? true

        guard min <= max else {
            return .failure("'min' (\(min)) must be less than or equal to 'max' (\(max))")
        }

        let results: [Double]
        if integer {
            let intMin = Int(min.rounded(.up))
            let intMax = Int(max.rounded(.down))
            guard intMin <= intMax else {
                return .failure("No integers exist in range [\(min), \(max)]")
            }
            results = (0..<count).map { _ in Double(Int.random(in: intMin...intMax)) }
        } else {
            results = (0..<count).map { _ in Double.random(in: min...max) }
        }

        context.log("Generated \(count) random number(s) in [\(min), \(max)]")

        if count == 1 {
            let value = integer ? String(Int(results[0])) : String(results[0])
            return .success("{\"result\": \(value)}")
        } else {
            let values = results.map { integer ? String(Int($0)) : String($0) }.joined(separator: ", ")
            return .success("{\"results\": [\(values)], \"count\": \(count)}")
        }
    }
}
