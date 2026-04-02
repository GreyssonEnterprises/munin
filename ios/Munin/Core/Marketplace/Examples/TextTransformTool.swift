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

// MARK: - TextTransformTool

/// Performs text transformations: case conversion, reversal, and statistics.
struct TextTransformTool: ToolProvider, Sendable {

    let manifest = ToolManifest(
        name: "text_transform",
        version: "1.0.0",
        description: "Transform text: uppercase, lowercase, capitalize, reverse, word count, character count, or trim whitespace.",
        author: ToolAuthor(name: "Munin", url: "https://heymunin.app"),
        license: "MIT",
        parameters: """
            {
                "type": "object",
                "properties": {
                    "text": { "type": "string", "description": "The text to transform" },
                    "operation": {
                        "type": "string",
                        "enum": ["uppercase", "lowercase", "capitalize", "reverse", "word_count", "char_count", "trim", "slug"],
                        "description": "The transformation to apply"
                    }
                },
                "required": ["text", "operation"],
                "additionalProperties": false
            }
            """,
        tags: ["text", "string", "transform", "utility"]
    )

    func execute(arguments: [String: Any], context: ToolContext) async throws -> ToolOutput {
        guard let text = arguments["text"] as? String,
              let operation = arguments["operation"] as? String else {
            return .failure("Missing required arguments: text (string), operation (string)")
        }

        context.log("Applying '\(operation)' to \(text.count) chars")

        switch operation.lowercased() {
        case "uppercase":
            return .success("{\"result\": \"\(escapeJSON(text.uppercased()))\"}")

        case "lowercase":
            return .success("{\"result\": \"\(escapeJSON(text.lowercased()))\"}")

        case "capitalize":
            let capitalized = text.capitalized
            return .success("{\"result\": \"\(escapeJSON(capitalized))\"}")

        case "reverse":
            let reversed = String(text.reversed())
            return .success("{\"result\": \"\(escapeJSON(reversed))\"}")

        case "word_count":
            let words = text.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
            return .success("{\"count\": \(words.count)}")

        case "char_count":
            return .success("{\"count\": \(text.count), \"count_no_spaces\": \(text.filter { !$0.isWhitespace }.count)}")

        case "trim":
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return .success("{\"result\": \"\(escapeJSON(trimmed))\"}")

        case "slug":
            let slug = text
                .lowercased()
                .replacingOccurrences(of: " ", with: "-")
                .filter { $0.isLetter || $0.isNumber || $0 == "-" }
            return .success("{\"result\": \"\(escapeJSON(slug))\"}")

        default:
            return .failure("Unknown operation '\(operation)'. Supported: uppercase, lowercase, capitalize, reverse, word_count, char_count, trim, slug")
        }
    }

    /// Escapes special characters for safe JSON string embedding.
    private func escapeJSON(_ string: String) -> String {
        string
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\t", with: "\\t")
    }
}
