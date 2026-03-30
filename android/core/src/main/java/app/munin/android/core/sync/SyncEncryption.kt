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

package app.munin.android.core.sync

import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/**
 * AES-256-GCM encryption and decryption with PBKDF2 key derivation.
 *
 * All synced data is encrypted client-side before leaving the device.
 * The passphrase is never stored — only held in memory during the session.
 */
class SyncEncryption {

    companion object {
        /** PBKDF2 iteration count (OWASP 2023 recommendation for HMAC-SHA256). */
        const val PBKDF2_ITERATIONS = 600_000

        /** Salt length in bytes. */
        const val SALT_LENGTH = 32

        /** GCM nonce length in bytes. */
        private const val GCM_NONCE_LENGTH = 12

        /** GCM authentication tag length in bits. */
        private const val GCM_TAG_LENGTH_BITS = 128

        /**
         * Generates a cryptographically secure random salt.
         *
         * @return 32 bytes of random data.
         */
        fun generateSalt(): ByteArray {
            val salt = ByteArray(SALT_LENGTH)
            SecureRandom().nextBytes(salt)
            return salt
        }
    }

    /**
     * Derives a 256-bit AES key from a passphrase and salt using PBKDF2-HMAC-SHA256.
     *
     * @param passphrase The user-provided passphrase.
     * @param salt A 32-byte random salt.
     * @return A [SecretKey] suitable for AES-256-GCM.
     */
    fun deriveKey(passphrase: String, salt: ByteArray): SecretKey {
        val factory = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
        val spec = PBEKeySpec(passphrase.toCharArray(), salt, PBKDF2_ITERATIONS, 256)
        val tmp = factory.generateSecret(spec)
        return SecretKeySpec(tmp.encoded, "AES")
    }

    /**
     * Encrypts data using AES-256-GCM.
     *
     * The output format is: `nonce (12 bytes) || ciphertext || tag (16 bytes)`.
     *
     * @param data The plaintext data to encrypt.
     * @param key The 256-bit AES key.
     * @return The combined nonce + ciphertext + authentication tag.
     */
    fun encrypt(data: ByteArray, key: SecretKey): ByteArray {
        val nonce = ByteArray(GCM_NONCE_LENGTH)
        SecureRandom().nextBytes(nonce)

        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        val spec = GCMParameterSpec(GCM_TAG_LENGTH_BITS, nonce)
        cipher.init(Cipher.ENCRYPT_MODE, key, spec)
        val ciphertextWithTag = cipher.doFinal(data)

        // Prepend nonce to ciphertext+tag.
        return nonce + ciphertextWithTag
    }

    /**
     * Decrypts AES-256-GCM encrypted data.
     *
     * Expects the input format: `nonce (12 bytes) || ciphertext || tag (16 bytes)`.
     *
     * @param data The combined nonce + ciphertext + tag.
     * @param key The 256-bit AES key.
     * @return The decrypted plaintext data.
     * @throws javax.crypto.AEADBadTagException if the passphrase is wrong.
     */
    fun decrypt(data: ByteArray, key: SecretKey): ByteArray {
        require(data.size > GCM_NONCE_LENGTH) { "Ciphertext too short" }

        val nonce = data.copyOfRange(0, GCM_NONCE_LENGTH)
        val ciphertextWithTag = data.copyOfRange(GCM_NONCE_LENGTH, data.size)

        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        val spec = GCMParameterSpec(GCM_TAG_LENGTH_BITS, nonce)
        cipher.init(Cipher.DECRYPT_MODE, key, spec)
        return cipher.doFinal(ciphertextWithTag)
    }
}
