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
import UIKit
import GRDB
@testable import PocketAgent

// MARK: - CameraToolTests

final class CameraToolTests: XCTestCase {

    private var dbQueue: DatabaseQueue!
    private var permissionStore: PermissionStore!
    private var auditStore: AuditStore!
    private var permissionManager: PermissionManager!
    private var imageStore: ImageStore!
    private var bridge: CameraUIBridge!
    private var tool: CameraTool!

    override func setUp() async throws {
        try await super.setUp()
        dbQueue          = try TestHelpers.makeDatabase()
        permissionStore  = PermissionStore(dbQueue: dbQueue)
        auditStore       = AuditStore(dbQueue: dbQueue)
        permissionManager = PermissionManager(
            permissionStore: permissionStore,
            auditStore: auditStore,
            systemBridge: SystemPermissionBridge()
        )
        // Grant all permissions by default.
        await permissionManager.setConfirmationHandler { _ in true }

        imageStore = ImageStore()
        bridge     = await CameraUIBridge()
        tool       = CameraTool(permissionManager: permissionManager,
                                imageStore: imageStore,
                                uiBridge: bridge)
    }

    override func tearDown() async throws {
        tool             = nil
        bridge           = nil
        imageStore       = nil
        permissionManager = nil
        auditStore       = nil
        permissionStore  = nil
        dbQueue          = nil
        try await super.tearDown()
    }

    // MARK: - Helpers

    private func makeTestImage(width: CGFloat = 400, height: CGFloat = 300) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height))
        return renderer.image { ctx in
            UIColor.systemGreen.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    /// Seeds a ProcessedImage directly into the store, bypassing camera UI.
    private func seedImage() async -> String {
        let image = makeTestImage()
        let processed = ImageProcessor.process(image)!
        return await imageStore.store(processed)
    }

    // MARK: - capture

    func testCaptureAction() async throws {
        // Deliver a test image from the main actor shortly after execute() begins waiting.
        let bridge = bridge!
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 10_000_000)  // 10 ms
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300))
            let img = renderer.image { ctx in
                UIColor.systemGreen.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
            }
            bridge.deliver(img)
        }

        let result = try await tool.execute(arguments: #"{"action":"capture","camera":"back"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"), "Result: \(result)")
        XCTAssertTrue(result.contains("Image captured"))
        XCTAssertTrue(result.contains("🆔"))
    }

    func testCancelledCapture() async throws {
        let bridge = bridge!
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 10_000_000)
            bridge.deliver(nil)  // cancel
        }

        let result = try await tool.execute(arguments: #"{"action":"capture"}"#)
        XCTAssertTrue(result.contains("cancelled"))
    }

    // MARK: - pick

    func testPickAction() async throws {
        let bridge = bridge!
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 10_000_000)
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300))
            let img = renderer.image { ctx in
                UIColor.systemGreen.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
            }
            bridge.deliver(img)
        }

        let result = try await tool.execute(arguments: #"{"action":"pick"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"), "Result: \(result)")
        XCTAssertTrue(result.contains("Photo selected"))
    }

    // MARK: - ocr

    func testOCRAction() async throws {
        let imageId = await seedImage()
        let result = try await tool.execute(arguments: #"{"action":"ocr","image_id":"\#(imageId)"}"#)
        // Solid-colour test image has no text — either "No text detected" or OCR result.
        XCTAssertFalse(result.hasPrefix("Error:"), "Result: \(result)")
        XCTAssertTrue(result.contains(imageId) || result.contains("No text detected"))
    }

    func testOCRMissingImageId() async throws {
        let result = try await tool.execute(arguments: #"{"action":"ocr"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testImageNotFound() async throws {
        let result = try await tool.execute(arguments: #"{"action":"ocr","image_id":"nonexistent-id"}"#)
        XCTAssertTrue(result.contains("Error:") && result.contains("not found"))
    }

    // MARK: - describe

    func testDescribeAction() async throws {
        let imageId = await seedImage()
        let result = try await tool.execute(arguments: #"{"action":"describe","image_id":"\#(imageId)"}"#)
        XCTAssertFalse(result.hasPrefix("Error:"), "Result: \(result)")

        // Should return valid JSON containing multimodal payload.
        let data = result.data(using: .utf8)!
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertNotNil(json)
        XCTAssertEqual(json?["image_id"] as? String, imageId)
        XCTAssertEqual(json?["multimodal"] as? Bool, true)
        XCTAssertNotNil(json?["base64"])
        XCTAssertEqual(json?["mime_type"] as? String, "image/jpeg")
    }

    func testDescribeMissingImageId() async throws {
        let result = try await tool.execute(arguments: #"{"action":"describe"}"#)
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    // MARK: - Permission denied

    func testPermissionDeniedCamera() async throws {
        await permissionManager.setPreference(.camera, preference: .alwaysDeny)
        let result = try await tool.execute(arguments: #"{"action":"capture"}"#)
        XCTAssertTrue(result.contains("Error:") && result.contains("denied"))
    }

    func testPermissionDeniedPhotos() async throws {
        await permissionManager.setPreference(.photos, preference: .alwaysDeny)
        let result = try await tool.execute(arguments: #"{"action":"pick"}"#)
        XCTAssertTrue(result.contains("Error:") && result.contains("denied"))
    }

    // MARK: - Invalid input

    func testInvalidJSON() async throws {
        let result = try await tool.execute(arguments: "not valid json")
        XCTAssertTrue(result.hasPrefix("Error:"))
    }

    func testUnknownAction() async throws {
        let result = try await tool.execute(arguments: #"{"action":"teleport"}"#)
        XCTAssertTrue(result.contains("Error:") && result.contains("Unknown action"))
    }
}
