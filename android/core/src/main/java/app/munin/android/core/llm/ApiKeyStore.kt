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

package app.munin.android.core.llm

import android.content.Context
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.core.content.edit
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import android.util.Base64

/// Secure API key storage using Android Keystore with biometric auth binding.
/// Mirrors iOS Keychain biometric usage.
class ApiKeyStore(context: Context) {
    private val prefs = context.getSharedPreferences("munin_keys", Context.MODE_PRIVATE)
    private val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    companion object {
        private const val KEY_ALIAS = "munin_api_key_encryption"
        private const val GCM_TAG_LENGTH = 128
        private const val AUTH_VALIDITY_SECONDS = 300 // 5 minute window
    }

    /// Store an API key for a provider.
    fun store(providerId: String, apiKey: String) {
        val secretKey = getOrCreateSecretKey()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secretKey)

        val encrypted = cipher.doFinal(apiKey.toByteArray(Charsets.UTF_8))
        val iv = cipher.iv

        prefs.edit {
            putString("${providerId}_key", Base64.encodeToString(encrypted, Base64.NO_WRAP))
            putString("${providerId}_iv", Base64.encodeToString(iv, Base64.NO_WRAP))
        }
    }

    /// Retrieve an API key for a provider.
    /// Returns null if the key has been invalidated (e.g., after biometric enrollment change).
    fun retrieve(providerId: String): String? {
        val encryptedB64 = prefs.getString("${providerId}_key", null) ?: return null
        val ivB64 = prefs.getString("${providerId}_iv", null) ?: return null

        val secretKey = try {
            getOrCreateSecretKey()
        } catch (_: java.security.InvalidKeyException) {
            clearInvalidatedKey(providerId)
            return null
        }

        return try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            val iv = Base64.decode(ivB64, Base64.NO_WRAP)
            cipher.init(Cipher.DECRYPT_MODE, secretKey, GCMParameterSpec(GCM_TAG_LENGTH, iv))

            val encrypted = Base64.decode(encryptedB64, Base64.NO_WRAP)
            val decrypted = cipher.doFinal(encrypted)
            String(decrypted, Charsets.UTF_8)
        } catch (_: java.security.InvalidKeyException) {
            clearInvalidatedKey(providerId)
            null
        }
    }

    /// Remove an invalidated key alias and clear the provider's encrypted prefs.
    private fun clearInvalidatedKey(providerId: String) {
        try { keyStore.deleteEntry(KEY_ALIAS) } catch (_: Exception) { /* best-effort */ }
        delete(providerId)
    }

    /// Delete an API key for a provider.
    fun delete(providerId: String) {
        prefs.edit {
            remove("${providerId}_key")
            remove("${providerId}_iv")
        }
    }

    /// Delete all stored API keys.
    fun deleteAll() {
        prefs.edit { clear() }
    }

    private fun getOrCreateSecretKey(): SecretKey {
        if (keyStore.containsAlias(KEY_ALIAS)) {
            val entry = keyStore.getEntry(KEY_ALIAS, null) as KeyStore.SecretKeyEntry
            return entry.secretKey
        }

        val keyGenerator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            "AndroidKeyStore"
        )

        val specBuilder = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setUserAuthenticationRequired(true)
            .setInvalidatedByBiometricEnrollment(true)

        // setUserAuthenticationParameters available on API 30+
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            specBuilder.setUserAuthenticationParameters(
                AUTH_VALIDITY_SECONDS,
                KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL
            )
        } else {
            @Suppress("DEPRECATION")
            specBuilder.setUserAuthenticationValidityDurationSeconds(AUTH_VALIDITY_SECONDS)
        }

        keyGenerator.init(specBuilder.build())
        return keyGenerator.generateKey()
    }
}
