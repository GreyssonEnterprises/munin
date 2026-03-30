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

// MARK: - ErrorRecoveryStrategy

/// Strategy for handling streaming errors during LLM interaction.
enum ErrorRecoveryStrategy: Sendable {
    case retry(maxAttempts: Int)
    case abort(reason: String)
    /// Message should be enqueued and resent once connectivity is restored.
    case queueForRetry
}

// MARK: - ErrorRecovery

/// Provides error classification and recovery execution for provider errors.
struct ErrorRecovery: Sendable {

    /// Classifies an error and returns the appropriate recovery strategy.
    static func strategy(for error: Error) -> ErrorRecoveryStrategy {
        if let providerError = error as? ProviderError {
            switch providerError {
            case .rateLimited:
                return .retry(maxAttempts: 3)
            case .serverError(let code) where code >= 500:
                return .retry(maxAttempts: 2)
            case .networkError:
                // Distinguish transient network errors from offline state.
                return .retry(maxAttempts: 2)
            case .invalidAPIKey:
                return .abort(reason: "Invalid API key. Please check your provider settings.")
            default:
                return .abort(reason: providerError.localizedDescription)
            }
        }
        // NSURLError -1009 = not connected to internet.
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorNotConnectedToInternet {
            return .queueForRetry
        }
        return .abort(reason: error.localizedDescription)
    }

    /// Returns `true` when the strategy indicates the operation should be
    /// placed in the offline queue rather than immediately retried or aborted.
    static func shouldQueue(error: Error) -> Bool {
        if case .queueForRetry = strategy(for: error) { return true }
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorNotConnectedToInternet
    }

    /// Calculates exponential backoff delay with jitter.
    /// delay = min(300ms * 2^attempt, 10s) * jitter(0.8...1.2)
    static func backoffDelay(attempt: Int) -> Duration {
        let baseMs = 300.0
        let maxMs = 10_000.0
        let exponential = min(baseMs * pow(2.0, Double(attempt)), maxMs)
        let jitter = Double.random(in: 0.8...1.2)
        let delayMs = exponential * jitter
        return .milliseconds(Int(delayMs))
    }

    /// Executes an operation with retry logic based on the recovery strategy.
    static func executeWithRetry<T: Sendable>(
        maxAttempts: Int,
        operation: @Sendable () async throws -> T
    ) async throws -> T {
        var lastError: Error?
        for attempt in 0..<maxAttempts {
            do {
                return try await operation()
            } catch {
                lastError = error
                let strategy = self.strategy(for: error)
                switch strategy {
                case .retry(let max) where attempt < max - 1:
                    let delay = backoffDelay(attempt: attempt)
                    try await Task.sleep(for: delay)
                    continue
                case .abort:
                    throw error
                default:
                    break
                }
            }
        }
        throw lastError ?? ProviderError.notImplemented
    }
}
