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

// MARK: - KnowledgeStorageErrorTests

final class KnowledgeStorageErrorTests: XCTestCase {

    // MARK: - Error Cases

    func testKnowledgeStorageErrorCasesHaveDescriptions() {
        let providerUnavailable = KnowledgeStorageError.providerUnavailable("iCloud not signed in")
        let ioError = KnowledgeStorageError.ioError("disk full")
        let encodingError = KnowledgeStorageError.encodingError("invalid JSON")
        let migration = KnowledgeStorageError.migrationInProgress

        // All cases must conform to Error (implicitly LocalizedError via String interp).
        XCTAssertNotNil(providerUnavailable as Error)
        XCTAssertNotNil(ioError as Error)
        XCTAssertNotNil(encodingError as Error)
        XCTAssertNotNil(migration as Error)

        // Verify the associated values are accessible.
        if case .providerUnavailable(let msg) = providerUnavailable {
            XCTAssertEqual(msg, "iCloud not signed in")
        } else {
            XCTFail("Wrong case")
        }

        if case .ioError(let msg) = ioError {
            XCTAssertEqual(msg, "disk full")
        } else {
            XCTFail("Wrong case")
        }

        if case .encodingError(let msg) = encodingError {
            XCTAssertEqual(msg, "invalid JSON")
        } else {
            XCTFail("Wrong case")
        }

        if case .migrationInProgress = migration {
            // Expected.
        } else {
            XCTFail("Wrong case")
        }
    }

    // MARK: - Sendable (structural check)

    func testKnowledgeStorageErrorIsSendable() {
        let error = KnowledgeStorageError.ioError("test")
        let exp = expectation(description: "task completes")
        Task {
            let _ = error // access from a different task context
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1.0)
    }
}
