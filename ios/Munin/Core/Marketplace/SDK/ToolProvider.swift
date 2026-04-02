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

// MARK: - ToolOutput

/// Result returned from a marketplace tool execution.
struct ToolOutput: Sendable, Equatable {
    /// Whether the tool executed successfully.
    let success: Bool
    /// Result data as a string (typically JSON-serialized).
    let data: String
    /// Human-readable error message when `success` is false.
    let error: String?

    /// Convenience factory for a successful result.
    static func success(_ data: String) -> ToolOutput {
        ToolOutput(success: true, data: data, error: nil)
    }

    /// Convenience factory for a failed result.
    static func failure(_ error: String) -> ToolOutput {
        ToolOutput(success: false, data: "", error: error)
    }
}

// MARK: - ToolProvider

/// Protocol for third-party tool implementations.
///
/// Conform to this protocol to create a marketplace tool. The ``manifest``
/// declares the tool's identity and requirements; ``execute(arguments:context:)``
/// performs the actual work.
///
/// ## Example
/// ```swift
/// struct UnitConverterTool: ToolProvider {
///     let manifest = ToolManifest(
///         name: "unit_converter",
///         version: "1.0.0",
///         description: "Convert between measurement units",
///         parameters: """
///             {"type":"object","properties":{"value":{"type":"number"},...},"required":["value","from","to"]}
///             """
///     )
///
///     func execute(arguments: [String: Any], context: ToolContext) async throws -> ToolOutput {
///         // ... conversion logic ...
///         return .success("{\"result\": 32}")
///     }
/// }
/// ```
protocol ToolProvider: Sendable {
    /// The tool's manifest declaring its identity, parameters, and requirements.
    var manifest: ToolManifest { get }

    /// Executes the tool with validated arguments.
    ///
    /// - Parameters:
    ///   - arguments: Parsed JSON arguments matching `manifest.parameters`.
    ///   - context: Runtime context for storage, logging, and optional network access.
    /// - Returns: A ``ToolOutput`` indicating success or failure.
    /// - Throws: Any error encountered during execution.
    func execute(arguments: [String: Any], context: ToolContext) async throws -> ToolOutput
}
