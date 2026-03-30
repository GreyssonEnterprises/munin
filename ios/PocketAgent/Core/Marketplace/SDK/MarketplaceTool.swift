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

// MARK: - MarketplaceTool

/// Bridges a ``ToolProvider`` to the existing ``AgentTool`` protocol.
///
/// This wrapper allows marketplace tools to be registered in the existing
/// ``ToolRegistry`` without any changes to the registry or agent loop.
/// It handles JSON argument parsing, context creation, timeout enforcement,
/// and result serialization.
struct MarketplaceTool: AgentTool, @unchecked Sendable {

    let name: String
    let description: String
    let parametersSchema: String

    /// The underlying tool provider implementation.
    private let provider: any ToolProvider

    /// Factory for creating execution contexts.
    private let contextFactory: @Sendable (String) async -> ToolContext

    // MARK: - Init

    /// Creates a bridge from a ``ToolProvider`` to ``AgentTool``.
    ///
    /// - Parameters:
    ///   - provider: The marketplace tool to wrap.
    ///   - contextFactory: Closure that creates a ``ToolContext`` for each execution.
    init(provider: any ToolProvider, contextFactory: @escaping @Sendable (String) async -> ToolContext) {
        self.name = provider.manifest.name
        self.description = provider.manifest.description
        self.parametersSchema = provider.manifest.parameters
        self.provider = provider
        self.contextFactory = contextFactory
    }

    // MARK: - Execution

    func execute(arguments: String) async throws -> String {
        // Create a scoped context for this execution.
        let context = await contextFactory(name)

        // Compute timeout from sandbox config.
        let sandbox = provider.manifest.sandbox
        let timeoutSeconds = Double(sandbox?.effectiveMaxMemoryMB ?? 50) > 256 ? 60.0 : 30.0

        // Capture the raw JSON string (Sendable) and parse inside the closure
        // to avoid capturing non-Sendable [String: Any] across task boundaries.
        let rawJSON = arguments
        let providerRef = self.provider

        // Execute with timeout using a child task + cancellation.
        let output: ToolOutput
        do {
            output = try await withTimeout(seconds: timeoutSeconds) {
                let args: [String: Any]
                if let data = rawJSON.data(using: .utf8),
                   let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    args = parsed
                } else {
                    args = [:]
                }
                return try await providerRef.execute(arguments: args, context: context)
            }
        } catch is TimeoutError {
            return "Error: Tool '\(name)' timed out after \(Int(timeoutSeconds))s"
        } catch let error as ToolContextError {
            return "Error: \(error.localizedDescription)"
        } catch {
            return "Error: Tool '\(name)' failed: \(error.localizedDescription)"
        }

        if output.success {
            return output.data
        } else {
            return "Error: \(output.error ?? "Unknown tool error")"
        }
    }
}

// MARK: - Timeout Helper

private struct TimeoutError: Error {}

/// Runs `operation` with a deadline. Throws ``TimeoutError`` if the
/// deadline elapses before the operation completes.
private func withTimeout<T: Sendable>(
    seconds: Double,
    operation: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            try await operation()
        }
        group.addTask {
            try await Task.sleep(for: .seconds(seconds))
            throw TimeoutError()
        }
        let result = try await group.next()!
        group.cancelAll()
        return result
    }
}
