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
import os

// MARK: - ToolContext

/// Runtime context provided to marketplace tools during execution.
///
/// Each tool receives a scoped context that provides:
/// - Per-tool key-value storage (persisted to disk)
/// - Structured logging
/// - Optional network access (gated by sandbox config)
///
/// The context is created fresh for each tool execution but storage persists
/// across executions.
actor ToolContext {

    /// The tool's unique identifier (from manifest.name).
    let toolName: String

    /// Per-tool key-value storage.
    private let storage: ToolStorage

    /// Whether this tool is allowed to make network requests.
    private let networkAllowed: Bool

    /// URLSession for network requests (shared, singleton).
    private let urlSession: URLSession

    /// Logger scoped to this tool.
    private let logger: Logger

    /// Timestamp when execution started, for timeout enforcement.
    private let startTime: ContinuousClock.Instant

    /// Maximum execution duration.
    private let timeout: Duration

    // MARK: - Init

    init(
        toolName: String,
        storage: ToolStorage,
        networkAllowed: Bool,
        urlSession: URLSession = .shared,
        timeout: Duration = .seconds(30)
    ) {
        self.toolName = toolName
        self.storage = storage
        self.networkAllowed = networkAllowed
        self.urlSession = urlSession
        self.logger = Logger(subsystem: "app.heymunin", category: "tool.\(toolName)")
        self.startTime = ContinuousClock.now
        self.timeout = timeout
    }

    // MARK: - Storage

    /// Retrieve a previously stored value by key.
    ///
    /// - Returns: The stored value, or `nil` if not found.
    func get(_ key: String) async -> String? {
        await storage.get(key: key, toolName: toolName)
    }

    /// Store a key-value pair for later retrieval.
    ///
    /// Values are persisted to SQLite and survive app restarts.
    func set(_ key: String, value: String) async {
        await storage.set(key: key, value: value, toolName: toolName)
    }

    /// Delete a stored value.
    func delete(_ key: String) async {
        await storage.delete(key: key, toolName: toolName)
    }

    // MARK: - Logging

    /// Log a debug message. Visible in developer console, not to end user.
    nonisolated func log(_ message: String) {
        logger.debug("[\(self.toolName)] \(message, privacy: .public)")
    }

    /// Log a warning message.
    nonisolated func logWarning(_ message: String) {
        logger.warning("[\(self.toolName)] \(message, privacy: .public)")
    }

    // MARK: - Network

    /// Make an HTTP request. Only available when `sandbox.network` is true.
    ///
    /// - Parameters:
    ///   - url: The URL to request.
    ///   - method: HTTP method (default: GET).
    ///   - headers: Additional HTTP headers.
    ///   - body: Request body data.
    /// - Returns: Response data and HTTP status code.
    /// - Throws: ``ToolContextError/networkNotAllowed`` if the tool's sandbox
    ///   disables network access.
    func fetch(
        url: URL,
        method: String = "GET",
        headers: [String: String] = [:],
        body: Data? = nil
    ) async throws -> (data: Data, statusCode: Int) {
        guard networkAllowed else {
            throw ToolContextError.networkNotAllowed(toolName)
        }

        try checkTimeout()

        var request = URLRequest(url: url)
        request.httpMethod = method
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        request.httpBody = body
        request.timeoutInterval = 15

        let (data, response) = try await urlSession.data(for: request)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        return (data, statusCode)
    }

    // MARK: - Timeout

    /// Checks whether execution has exceeded the allowed duration.
    ///
    /// - Throws: ``ToolContextError/timeout`` if the timeout has elapsed.
    func checkTimeout() throws {
        let elapsed = ContinuousClock.now - startTime
        if elapsed > timeout {
            throw ToolContextError.timeout(toolName, timeout)
        }
    }
}

// MARK: - ToolContextError

/// Errors thrown by ``ToolContext`` during tool execution.
enum ToolContextError: LocalizedError {
    /// The tool attempted a network request but its sandbox disables network access.
    case networkNotAllowed(String)
    /// The tool exceeded its maximum execution duration.
    case timeout(String, Duration)

    var errorDescription: String? {
        switch self {
        case .networkNotAllowed(let tool):
            return "Tool '\(tool)' is not allowed to make network requests (sandbox.network is false)"
        case .timeout(let tool, let duration):
            return "Tool '\(tool)' exceeded execution timeout of \(duration)"
        }
    }
}
