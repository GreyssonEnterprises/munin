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

// MARK: - AppError

/// Typed error hierarchy providing user-facing messages and developer debug detail.
///
/// All catch blocks across the app should use ``AppError/from(_:)`` to map raw
/// errors into the appropriate domain case, then set `appState.currentError`
/// for presentation.
enum AppError: LocalizedError, Sendable {
    case provider(ProviderAppError)
    case tool(ToolAppError)
    case storage(StorageAppError)
    case network(NetworkAppError)
    case permission(PermissionAppError)
    case unknown(String)

    var errorDescription: String? { userMessage }

    /// User-facing message shown in alerts.
    var userMessage: String {
        switch self {
        case .provider(let e): return e.userMessage
        case .tool(let e):     return e.userMessage
        case .storage(let e):  return e.userMessage
        case .network(let e):  return e.userMessage
        case .permission(let e): return e.userMessage
        case .unknown(let detail): return "Something went wrong: \(detail)"
        }
    }

    /// Developer-facing detail for logging.
    var debugDetail: String {
        switch self {
        case .provider(let e): return e.debugDetail
        case .tool(let e):     return e.debugDetail
        case .storage(let e):  return e.debugDetail
        case .network(let e):  return e.debugDetail
        case .permission(let e): return e.debugDetail
        case .unknown(let detail): return detail
        }
    }

    /// Maps any `Error` to the appropriate ``AppError`` case.
    static func from(_ error: Error) -> AppError {
        // Already an AppError — pass through.
        if let appError = error as? AppError { return appError }

        // Provider errors
        if let pe = error as? ProviderError {
            switch pe {
            case .invalidAPIKey:
                return .provider(.authenticationFailed)
            case .rateLimited:
                return .provider(.rateLimited(retryAfter: nil))
            case .serverError(let code):
                return .provider(.serverError(statusCode: code, message: nil))
            case .networkError(let underlying):
                return AppError.from(underlying)
            case .notImplemented:
                return .provider(.notConfigured)
            case .timeout:
                return .provider(.serverError(statusCode: 408, message: "Request timed out"))
            }
        }

        // Tool registry errors
        if let te = error as? ToolRegistryError {
            switch te {
            case .toolNotFound(let name):
                return .tool(.notFound(name: name))
            case .invalidArguments(let tool, let reason):
                return .tool(.invalidArguments(name: tool, detail: reason))
            case .rateLimitExceeded(let tool):
                return .tool(.executionFailed(name: tool, reason: "Rate limit exceeded"))
            }
        }

        // URLError (network layer)
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return .network(.noConnection)
            case .timedOut:
                return .network(.timeout)
            case .serverCertificateUntrusted, .serverCertificateHasBadDate,
                 .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid,
                 .clientCertificateRejected, .secureConnectionFailed:
                return .network(.sslError(detail: urlError.localizedDescription))
            default:
                return .network(.noConnection)
            }
        }

        return .unknown(error.localizedDescription)
    }
}

// MARK: - ProviderAppError

/// Errors originating from LLM provider interactions.
enum ProviderAppError: Sendable {
    case notConfigured
    case authenticationFailed
    case rateLimited(retryAfter: Int?)
    case serverError(statusCode: Int, message: String?)
    case invalidResponse(detail: String)

    var userMessage: String {
        switch self {
        case .notConfigured:
            return "No AI provider configured. Add one in Settings."
        case .authenticationFailed:
            return "Invalid API key. Please check your key in Settings."
        case .rateLimited:
            return "Rate limit reached. Please wait a moment and try again."
        case .serverError(let code, _):
            return "The AI service returned an error (HTTP \(code)). Please try again."
        case .invalidResponse:
            return "Received an unexpected response from the AI service."
        }
    }

    var debugDetail: String {
        switch self {
        case .notConfigured:
            return "ProviderAppError.notConfigured"
        case .authenticationFailed:
            return "ProviderAppError.authenticationFailed (HTTP 401)"
        case .rateLimited(let retryAfter):
            return "ProviderAppError.rateLimited(retryAfter: \(retryAfter.map(String.init) ?? "nil"))"
        case .serverError(let code, let message):
            return "ProviderAppError.serverError(\(code), \(message ?? "no message"))"
        case .invalidResponse(let detail):
            return "ProviderAppError.invalidResponse(\(detail))"
        }
    }
}

// MARK: - ToolAppError

/// Errors originating from tool lookup or execution.
enum ToolAppError: Sendable {
    case notFound(name: String)
    case executionFailed(name: String, reason: String)
    case invalidArguments(name: String, detail: String)

    var userMessage: String {
        switch self {
        case .notFound(let name):
            return "The tool \"\(name)\" is not available."
        case .executionFailed(let name, _):
            return "The tool \"\(name)\" encountered an error."
        case .invalidArguments(let name, _):
            return "Invalid input for tool \"\(name)\"."
        }
    }

    var debugDetail: String {
        switch self {
        case .notFound(let name):
            return "ToolAppError.notFound(\(name))"
        case .executionFailed(let name, let reason):
            return "ToolAppError.executionFailed(\(name), \(reason))"
        case .invalidArguments(let name, let detail):
            return "ToolAppError.invalidArguments(\(name), \(detail))"
        }
    }
}

// MARK: - StorageAppError

/// Errors originating from database or file operations.
enum StorageAppError: Sendable {
    case readFailed(entity: String, reason: String)
    case writeFailed(entity: String, reason: String)
    case deleteFailed(entity: String, reason: String)

    var userMessage: String {
        switch self {
        case .readFailed(let entity, _):
            return "Failed to load \(entity)."
        case .writeFailed(let entity, _):
            return "Failed to save \(entity)."
        case .deleteFailed(let entity, _):
            return "Failed to delete \(entity)."
        }
    }

    var debugDetail: String {
        switch self {
        case .readFailed(let entity, let reason):
            return "StorageAppError.readFailed(\(entity), \(reason))"
        case .writeFailed(let entity, let reason):
            return "StorageAppError.writeFailed(\(entity), \(reason))"
        case .deleteFailed(let entity, let reason):
            return "StorageAppError.deleteFailed(\(entity), \(reason))"
        }
    }
}

// MARK: - NetworkAppError

/// Errors originating from network connectivity or TLS.
enum NetworkAppError: Sendable {
    case noConnection
    case timeout
    case sslError(detail: String)

    var userMessage: String {
        switch self {
        case .noConnection:
            return "No internet connection. Please check your network."
        case .timeout:
            return "The request timed out. Please try again."
        case .sslError:
            return "Secure connection failed. Please try again later."
        }
    }

    var debugDetail: String {
        switch self {
        case .noConnection:
            return "NetworkAppError.noConnection"
        case .timeout:
            return "NetworkAppError.timeout"
        case .sslError(let detail):
            return "NetworkAppError.sslError(\(detail))"
        }
    }
}

// MARK: - PermissionAppError

/// Errors related to device capability permissions.
enum PermissionAppError: Sendable {
    case denied(capability: String)
    case restricted(capability: String)

    var userMessage: String {
        switch self {
        case .denied(let capability):
            return "\(capability) access denied. Enable it in Settings."
        case .restricted(let capability):
            return "\(capability) access is restricted on this device."
        }
    }

    var debugDetail: String {
        switch self {
        case .denied(let capability):
            return "PermissionAppError.denied(\(capability))"
        case .restricted(let capability):
            return "PermissionAppError.restricted(\(capability))"
        }
    }
}
