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

import UIKit

// MARK: - CameraTool

/// Agent tool for capturing and analysing images via the device camera or photo library.
///
/// Supported actions:
/// - **capture** – takes a photo with the front or back camera
/// - **pick**    – lets the user select an image from Photos
/// - **ocr**     – runs Vision text recognition on a previously stored image
/// - **describe** – returns image metadata and Base64 data for multimodal LLM injection
struct CameraTool: AgentTool {

    let name = "camera_tool"
    let description = "Capture or pick photos, run OCR, or prepare images for vision-capable LLMs."

    let parametersSchema = """
    {
      "type": "object",
      "properties": {
        "action": {
          "type": "string",
          "enum": ["capture","pick","ocr","describe"],
          "description": "Camera action to perform"
        },
        "camera":   {"type":"string","enum":["front","back"],"description":"Camera to use (capture only, default: back)"},
        "image_id": {"type":"string","description":"Stored image identifier (ocr / describe)"}
      },
      "required": ["action"]
    }
    """

    private let permissionManager: PermissionManager
    private let imageStore: ImageStore
    private let uiBridge: CameraUIBridge

    init(permissionManager: PermissionManager,
         imageStore: ImageStore = ImageStore(),
         uiBridge: CameraUIBridge) {
        self.permissionManager = permissionManager
        self.imageStore        = imageStore
        self.uiBridge          = uiBridge
    }

    // MARK: - AgentTool

    func execute(arguments: String) async throws -> String {
        guard let data   = arguments.data(using: .utf8),
              let json   = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let action = json["action"] as? String else {
            return "Error: Invalid arguments. Expected {\"action\": \"...\"}"
        }

        Log.tools.info("camera_tool: action=\(action, privacy: .public)")

        switch action {
        case "capture": return await captureAction(json: json)
        case "pick":    return await pickAction()
        case "ocr":     return await ocrAction(json: json)
        case "describe":return await describeAction(json: json)
        default:
            return "Error: Unknown action '\(action)'. Valid: capture, pick, ocr, describe."
        }
    }

    // MARK: - capture

    private func captureAction(json: [String: Any]) async -> String {
        let capability: DeviceCapability = .camera
        let status = await permissionManager.requestAccess(capability, toolName: name, conversationId: nil)
        guard status == .allowed else {
            return "Error: Camera access denied. Enable camera access in Settings."
        }

        let camera = json["camera"] as? String ?? "back"
        let rawImage = await uiBridge.requestCapture(camera: camera)

        guard let image = rawImage else {
            return "Capture cancelled."
        }

        guard let processed = ImageProcessor.process(image) else {
            return "Error: \(CameraToolError.imageProcessingFailed.errorDescription!)"
        }

        let imageId = await imageStore.store(processed)
        Log.tools.info("camera_tool: captured image id=\(imageId, privacy: .public) size=\(processed.byteCount)B")
        return "Image captured.\n🆔 \(imageId)\n📐 \(Int(processed.processedSize.width))×\(Int(processed.processedSize.height))\n💾 \(processed.byteCount) bytes"
    }

    // MARK: - pick

    private func pickAction() async -> String {
        let status = await permissionManager.requestAccess(.photos, toolName: name, conversationId: nil)
        guard status == .allowed else {
            return "Error: Photo library access denied. Enable Photos access in Settings."
        }

        let rawImage = await uiBridge.requestPick()

        guard let image = rawImage else {
            return "Photo selection cancelled."
        }

        guard let processed = ImageProcessor.process(image) else {
            return "Error: \(CameraToolError.imageProcessingFailed.errorDescription!)"
        }

        let imageId = await imageStore.store(processed)
        Log.tools.info("camera_tool: picked image id=\(imageId, privacy: .public) size=\(processed.byteCount)B")
        return "Photo selected.\n🆔 \(imageId)\n📐 \(Int(processed.processedSize.width))×\(Int(processed.processedSize.height))\n💾 \(processed.byteCount) bytes"
    }

    // MARK: - ocr

    private func ocrAction(json: [String: Any]) async -> String {
        guard let imageId = json["image_id"] as? String, !imageId.isEmpty else {
            return "Error: ocr requires image_id."
        }

        guard let processed = await imageStore.fetch(imageId) else {
            return "Error: \(CameraToolError.imageNotFound(imageId).errorDescription!)"
        }

        guard let imageData = Data(base64Encoded: processed.base64Data),
              let image = UIImage(data: imageData) else {
            return "Error: \(CameraToolError.imageProcessingFailed.errorDescription!)"
        }

        do {
            let text = try await ImageProcessor.performOCR(image)
            if text.isEmpty {
                return "No text detected in image \(imageId)."
            }
            Log.tools.info("camera_tool: OCR completed for id=\(imageId, privacy: .public)")
            return "OCR result for image \(imageId):\n\n\(text)"
        } catch {
            Log.tools.error("camera_tool: OCR error: \(error)")
            return "Error: OCR failed: \(error.localizedDescription)"
        }
    }

    // MARK: - describe

    private func describeAction(json: [String: Any]) async -> String {
        guard let imageId = json["image_id"] as? String, !imageId.isEmpty else {
            return "Error: describe requires image_id."
        }

        guard let processed = await imageStore.fetch(imageId) else {
            return "Error: \(CameraToolError.imageNotFound(imageId).errorDescription!)"
        }

        // Return a JSON payload the agent loop can attach as a MessageAttachment.
        let payload: [String: Any] = [
            "image_id":    processed.id,
            "base64":      processed.base64Data,
            "mime_type":   "image/jpeg",
            "width":       Int(processed.processedSize.width),
            "height":      Int(processed.processedSize.height),
            "byte_count":  processed.byteCount,
            "multimodal":  true
        ]

        if let payloadData = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
           let payloadStr  = String(data: payloadData, encoding: .utf8) {
            return payloadStr
        }
        return "Error: Failed to serialize image descriptor."
    }
}
