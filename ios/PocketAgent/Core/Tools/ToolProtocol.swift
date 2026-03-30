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

/// Defines a tool the agent can invoke on behalf of the LLM.
///
/// Register conforming types with ``ToolRegistry`` so ``AgentLoop`` can
/// dispatch tool calls automatically. The ``name`` property must exactly match
/// the function-call name the LLM emits.
///
/// ## Example — minimal tool
/// ```swift
/// struct GreetTool: AgentTool {
///     let name = "greet"
///     let description = "Returns a greeting for the given name."
///     let parametersSchema = """
///         {"type":"object","properties":{"name":{"type":"string"}},"required":["name"]}
///         """
///
///     func execute(arguments: String) async throws -> String {
///         struct Args: Decodable { let name: String }
///         let args = try JSONDecoder().decode(Args.self, from: Data(arguments.utf8))
///         return "Hello, \(args.name)!"
///     }
/// }
/// ```
protocol AgentTool: Sendable {
    /// Stable identifier matching the LLM's tool-call name.
    var name: String { get }
    /// Human-readable description sent to the LLM in the tools list.
    var description: String { get }
    /// JSON Schema string describing the tool's input parameters.
    var parametersSchema: String { get }

    /// Executes the tool with the given JSON arguments.
    ///
    /// - Parameter arguments: A JSON-encoded string whose shape matches
    ///   ``parametersSchema``.
    /// - Returns: A result string (plain text or JSON) passed back to the LLM.
    /// - Throws: Any error encountered during execution; the agent loop wraps
    ///   the error message and feeds it back to the LLM as a tool result.
    func execute(arguments: String) async throws -> String
}
