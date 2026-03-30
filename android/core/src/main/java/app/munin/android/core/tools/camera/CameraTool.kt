/*
 * Copyright 2026 Munin Contributors
 * SPDX-License-Identifier: Apache-2.0
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

package app.munin.android.core.tools.camera

import app.munin.android.core.permissions.AuditStore
import app.munin.android.core.permissions.DeviceCapability
import app.munin.android.core.permissions.PermissionDeniedException
import app.munin.android.core.permissions.PermissionManager
import app.munin.android.core.tools.AgentTool
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/// Tool for capturing photos, picking images from gallery, and OCR text extraction.
/// Requires DeviceCapability.CAMERA or DeviceCapability.PHOTO_LIBRARY.
class CameraTool(
    private val permissionManager: PermissionManager,
    private val auditStore: AuditStore,
    private val cameraProvider: CameraProvider,
    private val imageStore: ImageStore,
    private val imageProcessor: ImageProcessor,
) : AgentTool {
    override val name = "camera_tool"
    override val description = "Capture photos, pick images from gallery, and extract text from images using OCR."
    override val parametersSchema = """
        {
            "type": "object",
            "properties": {
                "operation": {
                    "type": "string",
                    "enum": ["capture_photo", "pick_from_gallery", "extract_text"],
                    "description": "The operation to perform"
                },
                "image_id": {
                    "type": "string",
                    "description": "Image ID for 'extract_text' operation (from a previous capture/pick)"
                }
            },
            "required": ["operation"]
        }
    """.trimIndent()

    private val json = Json { ignoreUnknownKeys = true }

    override suspend fun execute(arguments: String): String {
        return try {
            val args = json.parseToJsonElement(arguments).jsonObject
            val operation = args["operation"]?.jsonPrimitive?.content
                ?: return "Error: Missing 'operation' parameter"

            val result = when (operation) {
                "capture_photo" -> capturePhoto()
                "pick_from_gallery" -> pickFromGallery()
                "extract_text" -> extractText(args)
                else -> "Error: Unknown operation '$operation'. Use 'capture_photo', 'pick_from_gallery', or 'extract_text'."
            }

            auditStore.logToolExecution(name, success = true, detail = "operation=$operation")
            result
        } catch (e: PermissionDeniedException) {
            "Error: Camera/photo library permission not granted. Please enable access in settings."
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            auditStore.logToolExecution(name, success = false, detail = e.message)
            "Error: Camera operation failed - ${e.message}"
        }
    }

    private suspend fun capturePhoto(): String {
        permissionManager.requireAuthorization(DeviceCapability.CAMERA, name)

        val imageData = cameraProvider.capturePhoto()
            ?: return "Error: Failed to capture photo. Camera may be unavailable."

        val processed = imageProcessor.prepareForLLM(imageData)
        val imageId = imageStore.save(processed)

        return "Photo captured and saved.\n  Image ID: $imageId\n  Size: ${processed.size} bytes\n  Use 'extract_text' with this image_id to read text from the photo."
    }

    private suspend fun pickFromGallery(): String {
        permissionManager.requireAuthorization(DeviceCapability.PHOTO_LIBRARY, name)

        val imageData = cameraProvider.pickFromGallery()
            ?: return "Error: No image selected from gallery."

        val processed = imageProcessor.prepareForLLM(imageData)
        val imageId = imageStore.save(processed)

        return "Image selected from gallery.\n  Image ID: $imageId\n  Size: ${processed.size} bytes\n  Use 'extract_text' with this image_id to read text from the image."
    }

    private suspend fun extractText(args: kotlinx.serialization.json.JsonObject): String {
        val imageId = args["image_id"]?.jsonPrimitive?.content
            ?: return "Error: Missing 'image_id' parameter. Capture or pick an image first."

        val imageData = imageStore.get(imageId)
            ?: return "Error: No image found with ID '$imageId'. It may have been deleted."

        val text = cameraProvider.extractText(imageData)

        return if (text.isNullOrBlank()) {
            "No text detected in the image."
        } else {
            "Extracted text:\n$text"
        }
    }
}
