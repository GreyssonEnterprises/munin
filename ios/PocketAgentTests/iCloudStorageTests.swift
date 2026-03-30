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
import Foundation
@testable import PocketAgent

// MARK: - iCloudStorageTests

final class iCloudStorageTests: XCTestCase {

    // MARK: - Availability

    func testIsUnavailableWhenICloudNotSignedIn() async {
        // On CI and most simulators there is no iCloud account, so
        // ubiquityIdentityToken is nil and the provider must report unavailable.
        // Skip when a real iCloud account is present (device tester scenario).
        let storage = iCloudStorage()
        let available = await storage.isAvailable
        if FileManager.default.ubiquityIdentityToken == nil {
            XCTAssertFalse(available, "Should be unavailable when iCloud is not signed in")
        } else {
            // Device with a real iCloud account — availability depends on entitlements.
            // Just assert it doesn't crash.
            _ = available
        }
    }

    // MARK: - Error When Unavailable

    func testSaveThrowsProviderUnavailableWhenNotSignedIn() async {
        guard FileManager.default.ubiquityIdentityToken == nil else {
            // Skip on real devices with iCloud.
            return
        }
        let storage = iCloudStorage()
        let topic = CrystalizedTopic(id: "cloud-1", title: "T", content: "C")
        do {
            try await storage.save(topic)
            XCTFail("Expected providerUnavailable error")
        } catch KnowledgeStorageError.providerUnavailable {
            // Expected.
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testListAllThrowsProviderUnavailableWhenNotSignedIn() async {
        guard FileManager.default.ubiquityIdentityToken == nil else { return }
        let storage = iCloudStorage()
        do {
            _ = try await storage.listAll()
            XCTFail("Expected providerUnavailable error")
        } catch KnowledgeStorageError.providerUnavailable {
            // Expected.
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testDeleteThrowsProviderUnavailableWhenNotSignedIn() async {
        guard FileManager.default.ubiquityIdentityToken == nil else { return }
        let storage = iCloudStorage()
        do {
            _ = try await storage.delete(id: "any")
            XCTFail("Expected providerUnavailable error")
        } catch KnowledgeStorageError.providerUnavailable {
            // Expected.
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }
}
