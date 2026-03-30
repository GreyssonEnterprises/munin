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

import XCTest
@testable import PocketAgent

/// Tests for the ``AppError`` typed error hierarchy and mapping logic.
final class AppErrorTests: XCTestCase {

    // MARK: - AppError.from() Mapping

    func testURLErrorNotConnectedMapsToNetworkNoConnection() {
        let error = URLError(.notConnectedToInternet)
        let appError = AppError.from(error)
        if case .network(.noConnection) = appError {
            // pass
        } else {
            XCTFail("Expected .network(.noConnection), got \(appError)")
        }
    }

    func testURLErrorTimedOutMapsToNetworkTimeout() {
        let error = URLError(.timedOut)
        let appError = AppError.from(error)
        if case .network(.timeout) = appError {
            // pass
        } else {
            XCTFail("Expected .network(.timeout), got \(appError)")
        }
    }

    func testURLErrorSSLMapsToNetworkSslError() {
        let error = URLError(.serverCertificateUntrusted)
        let appError = AppError.from(error)
        if case .network(.sslError) = appError {
            // pass
        } else {
            XCTFail("Expected .network(.sslError), got \(appError)")
        }
    }

    func testProviderInvalidAPIKeyMapsToProviderAuthFailed() {
        let error = ProviderError.invalidAPIKey
        let appError = AppError.from(error)
        if case .provider(.authenticationFailed) = appError {
            // pass
        } else {
            XCTFail("Expected .provider(.authenticationFailed), got \(appError)")
        }
    }

    func testProviderRateLimitedMapsToProviderRateLimited() {
        let error = ProviderError.rateLimited
        let appError = AppError.from(error)
        if case .provider(.rateLimited) = appError {
            // pass
        } else {
            XCTFail("Expected .provider(.rateLimited), got \(appError)")
        }
    }

    func testProviderServerErrorMapsToProviderServerError() {
        let error = ProviderError.serverError(502)
        let appError = AppError.from(error)
        if case .provider(.serverError(502, _)) = appError {
            // pass
        } else {
            XCTFail("Expected .provider(.serverError(502)), got \(appError)")
        }
    }

    func testProviderNetworkErrorUnwrapsToNetworkError() {
        let error = ProviderError.networkError(URLError(.timedOut))
        let appError = AppError.from(error)
        if case .network(.timeout) = appError {
            // pass
        } else {
            XCTFail("Expected .network(.timeout), got \(appError)")
        }
    }

    func testToolNotFoundMapsToToolNotFound() {
        let error = ToolRegistryError.toolNotFound("weather")
        let appError = AppError.from(error)
        if case .tool(.notFound("weather")) = appError {
            // pass
        } else {
            XCTFail("Expected .tool(.notFound(\"weather\")), got \(appError)")
        }
    }

    func testToolInvalidArgumentsMapsToToolInvalidArguments() {
        let error = ToolRegistryError.invalidArguments(tool: "calc", reason: "missing operand")
        let appError = AppError.from(error)
        if case .tool(.invalidArguments("calc", "missing operand")) = appError {
            // pass
        } else {
            XCTFail("Expected .tool(.invalidArguments), got \(appError)")
        }
    }

    func testToolRateLimitExceededMapsToToolExecutionFailed() {
        let error = ToolRegistryError.rateLimitExceeded(tool: "web_search")
        let appError = AppError.from(error)
        if case .tool(.executionFailed("web_search", _)) = appError {
            // pass
        } else {
            XCTFail("Expected .tool(.executionFailed), got \(appError)")
        }
    }

    func testUnknownNSErrorMapsToUnknown() {
        let error = NSError(domain: "com.test", code: 42, userInfo: [NSLocalizedDescriptionKey: "test error"])
        let appError = AppError.from(error)
        if case .unknown(let detail) = appError {
            XCTAssertTrue(detail.contains("test error"))
        } else {
            XCTFail("Expected .unknown, got \(appError)")
        }
    }

    func testAppErrorPassesThrough() {
        let original = AppError.provider(.notConfigured)
        let mapped = AppError.from(original)
        if case .provider(.notConfigured) = mapped {
            // pass
        } else {
            XCTFail("Expected pass-through, got \(mapped)")
        }
    }

    // MARK: - User Messages

    func testProviderUserMessageIsNonEmpty() {
        let cases: [AppError] = [
            .provider(.notConfigured),
            .provider(.authenticationFailed),
            .provider(.rateLimited(retryAfter: nil)),
            .provider(.serverError(statusCode: 500, message: nil)),
            .provider(.invalidResponse(detail: "bad json")),
        ]
        for error in cases {
            XCTAssertFalse(error.userMessage.isEmpty, "userMessage should not be empty for \(error)")
        }
    }

    func testToolUserMessageIsNonEmpty() {
        let cases: [AppError] = [
            .tool(.notFound(name: "x")),
            .tool(.executionFailed(name: "x", reason: "fail")),
            .tool(.invalidArguments(name: "x", detail: "bad")),
        ]
        for error in cases {
            XCTAssertFalse(error.userMessage.isEmpty)
        }
    }

    func testStorageUserMessageIsNonEmpty() {
        let cases: [AppError] = [
            .storage(.readFailed(entity: "messages", reason: "db locked")),
            .storage(.writeFailed(entity: "message", reason: "disk full")),
            .storage(.deleteFailed(entity: "conversation", reason: "constraint")),
        ]
        for error in cases {
            XCTAssertFalse(error.userMessage.isEmpty)
        }
    }

    func testNetworkUserMessageIsNonEmpty() {
        let cases: [AppError] = [
            .network(.noConnection),
            .network(.timeout),
            .network(.sslError(detail: "cert expired")),
        ]
        for error in cases {
            XCTAssertFalse(error.userMessage.isEmpty)
        }
    }

    // MARK: - User Messages Do Not Expose Internals

    func testStorageUserMessageDoesNotExposeReason() {
        let error = AppError.storage(.readFailed(entity: "messages", reason: "SQLITE_BUSY"))
        XCTAssertFalse(error.userMessage.contains("SQLITE_BUSY"))
    }

    func testToolUserMessageDoesNotExposeDetail() {
        let error = AppError.tool(.invalidArguments(name: "calc", detail: "expected Int, got String"))
        XCTAssertFalse(error.userMessage.contains("expected Int"))
    }

    // MARK: - Debug Detail Contains Technical Info

    func testDebugDetailContainsTechnicalInfo() {
        let error = AppError.storage(.readFailed(entity: "messages", reason: "SQLITE_BUSY"))
        XCTAssertTrue(error.debugDetail.contains("SQLITE_BUSY"))
    }

    func testToolDebugDetailContainsToolName() {
        let error = AppError.tool(.notFound(name: "weather"))
        XCTAssertTrue(error.debugDetail.contains("weather"))
    }

    // MARK: - LocalizedError Conformance

    func testErrorDescriptionMatchesUserMessage() {
        let error = AppError.network(.timeout)
        XCTAssertEqual(error.errorDescription, error.userMessage)
    }

    // MARK: - Permission Errors

    func testPermissionDeniedUserMessage() {
        let error = AppError.permission(.denied(capability: "Camera"))
        XCTAssertTrue(error.userMessage.contains("Camera"))
        XCTAssertTrue(error.userMessage.contains("denied"))
    }
}
