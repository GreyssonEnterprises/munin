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
import app.munin.android.core.permissions.FakeAuditDao
import app.munin.android.core.permissions.FakePermissionChecker
import app.munin.android.core.permissions.PermissionManager
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class CameraToolTest {
    private lateinit var tool: CameraTool
    private lateinit var cameraProvider: FakeCameraProvider
    private lateinit var imageStore: FakeImageStore
    private lateinit var imageProcessor: FakeImageProcessor
    private lateinit var manager: PermissionManager

    @Before
    fun setUp() {
        val auditDao = FakeAuditDao()
        val checker = FakePermissionChecker()
        checker.grantAll()
        val auditStore = AuditStore(auditDao)
        manager = PermissionManager(auditDao, checker, auditStore)
        cameraProvider = FakeCameraProvider()
        imageStore = FakeImageStore()
        imageProcessor = FakeImageProcessor()
        tool = CameraTool(manager, auditStore, cameraProvider, imageStore, imageProcessor)
    }

    private suspend fun grantCamera() {
        manager.grant(DeviceCapability.CAMERA)
    }

    private suspend fun grantPhotoLibrary() {
        manager.grant(DeviceCapability.PHOTO_LIBRARY)
    }

    @Test
    fun `capture_photo saves and returns image id`() = runTest {
        grantCamera()
        cameraProvider.captureResult = byteArrayOf(1, 2, 3)
        val result = tool.execute("""{"operation": "capture_photo"}""")
        assertTrue(result.contains("Photo captured"))
        assertTrue(result.contains("Image ID"))
    }

    @Test
    fun `capture_photo returns error when camera fails`() = runTest {
        grantCamera()
        cameraProvider.captureResult = null
        val result = tool.execute("""{"operation": "capture_photo"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("Failed to capture"))
    }

    @Test
    fun `capture_photo requires camera permission`() = runTest {
        // Don't grant camera
        val result = tool.execute("""{"operation": "capture_photo"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("permission"))
    }

    @Test
    fun `pick_from_gallery saves and returns image id`() = runTest {
        grantPhotoLibrary()
        cameraProvider.pickResult = byteArrayOf(4, 5, 6)
        val result = tool.execute("""{"operation": "pick_from_gallery"}""")
        assertTrue(result.contains("Image selected"))
        assertTrue(result.contains("Image ID"))
    }

    @Test
    fun `pick_from_gallery returns error when no selection`() = runTest {
        grantPhotoLibrary()
        cameraProvider.pickResult = null
        val result = tool.execute("""{"operation": "pick_from_gallery"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("No image selected"))
    }

    @Test
    fun `extract_text returns recognized text`() = runTest {
        grantCamera()
        val imageData = byteArrayOf(1, 2, 3)
        cameraProvider.captureResult = imageData
        // First capture to get an ID
        val captureResult = tool.execute("""{"operation": "capture_photo"}""")
        val imageId = imageStore.savedImages.keys.first()

        cameraProvider.extractedText = "Hello World"
        val result = tool.execute("""{"operation": "extract_text", "image_id": "$imageId"}""")
        assertTrue(result.contains("Hello World"))
    }

    @Test
    fun `extract_text with unknown id returns error`() = runTest {
        val result = tool.execute("""{"operation": "extract_text", "image_id": "nonexistent"}""")
        assertTrue(result.contains("Error") || result.contains("No image found"))
    }

    @Test
    fun `extract_text without image_id returns error`() = runTest {
        val result = tool.execute("""{"operation": "extract_text"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("image_id"))
    }

    @Test
    fun `missing operation returns error`() = runTest {
        val result = tool.execute("""{}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("operation"))
    }

    @Test
    fun `unknown operation returns error`() = runTest {
        val result = tool.execute("""{"operation": "delete_photo"}""")
        assertTrue(result.contains("Error"))
        assertTrue(result.contains("Unknown operation"))
    }
}

class FakeCameraProvider : CameraProvider {
    var captureResult: ByteArray? = byteArrayOf(1, 2, 3)
    var pickResult: ByteArray? = byteArrayOf(4, 5, 6)
    var extractedText: String? = null

    override suspend fun capturePhoto(): ByteArray? = captureResult
    override suspend fun pickFromGallery(): ByteArray? = pickResult
    override suspend fun extractText(imageData: ByteArray): String? = extractedText
}

class FakeImageStore : ImageStore {
    val savedImages = mutableMapOf<String, ByteArray>()
    private var nextId = 1

    override suspend fun save(data: ByteArray, mimeType: String): String {
        val id = "img-${nextId++}"
        savedImages[id] = data
        return id
    }

    override suspend fun get(id: String): ByteArray? = savedImages[id]

    override suspend fun delete(id: String): Boolean = savedImages.remove(id) != null

    override fun getUri(id: String): String? = if (id in savedImages) "file://fake/$id" else null
}

class FakeImageProcessor : ImageProcessor {
    override suspend fun resize(data: ByteArray, maxWidth: Int, maxHeight: Int): ByteArray = data
    override suspend fun compress(data: ByteArray, quality: Int): ByteArray = data
}
