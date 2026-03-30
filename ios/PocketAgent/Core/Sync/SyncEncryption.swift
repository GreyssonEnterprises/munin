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

import CommonCrypto
import CryptoKit
import Foundation
import os

// MARK: - SyncEncryptionError

/// Errors thrown by ``SyncEncryption`` operations.
enum SyncEncryptionError: Error, Sendable {
    /// The ciphertext data is too short to contain a valid nonce + tag.
    case invalidCiphertext
    /// Decryption failed — typically a wrong passphrase.
    case decryptionFailed(String)
}

// MARK: - SyncEncryption

/// AES-256-GCM encryption and decryption with PBKDF2 key derivation.
///
/// All synced data is encrypted client-side before leaving the device.
/// The passphrase is never stored — only held in memory during the session.
struct SyncEncryption: Sendable {

    /// PBKDF2 iteration count (OWASP 2023 recommendation for HMAC-SHA256).
    static let pbkdf2Iterations = 600_000

    /// Salt length in bytes.
    static let saltLength = 32

    // MARK: - Key Derivation

    /// Derives a 256-bit symmetric key from a passphrase and salt using PBKDF2-HMAC-SHA256.
    ///
    /// - Parameters:
    ///   - passphrase: The user-provided passphrase.
    ///   - salt: A 32-byte random salt (generated once per device, stored in Keychain).
    /// - Returns: A 256-bit ``SymmetricKey`` suitable for AES-256-GCM.
    func deriveKey(passphrase: String, salt: Data) -> SymmetricKey {
        let passphraseData = Data(passphrase.utf8)
        // CryptoKit doesn't expose PBKDF2 directly; use CommonCrypto via bridging.
        var derivedKey = Data(count: 32)
        derivedKey.withUnsafeMutableBytes { derivedBytes in
            passphraseData.withUnsafeBytes { passphraseBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passphraseBytes.baseAddress?.assumingMemoryBound(to: Int8.self),
                        passphraseData.count,
                        saltBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(Self.pbkdf2Iterations),
                        derivedBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                        32
                    )
                }
            }
        }
        return SymmetricKey(data: derivedKey)
    }

    // MARK: - Encrypt

    /// Encrypts data using AES-256-GCM.
    ///
    /// The output format is: `nonce (12 bytes) || ciphertext || tag (16 bytes)`.
    ///
    /// - Parameters:
    ///   - data: The plaintext data to encrypt.
    ///   - key: The 256-bit symmetric key.
    /// - Returns: The combined nonce + ciphertext + authentication tag.
    func encrypt(_ data: Data, using key: SymmetricKey) throws -> Data {
        let sealedBox = try AES.GCM.seal(data, using: key)
        guard let combined = sealedBox.combined else {
            throw SyncEncryptionError.invalidCiphertext
        }
        return combined
    }

    // MARK: - Decrypt

    /// Decrypts AES-256-GCM encrypted data.
    ///
    /// Expects the input format: `nonce (12 bytes) || ciphertext || tag (16 bytes)`.
    ///
    /// - Parameters:
    ///   - data: The combined nonce + ciphertext + tag.
    ///   - key: The 256-bit symmetric key.
    /// - Returns: The decrypted plaintext data.
    func decrypt(_ data: Data, using key: SymmetricKey) throws -> Data {
        do {
            let sealedBox = try AES.GCM.SealedBox(combined: data)
            return try AES.GCM.open(sealedBox, using: key)
        } catch {
            throw SyncEncryptionError.decryptionFailed(error.localizedDescription)
        }
    }

    // MARK: - Salt Generation

    /// Generates a cryptographically secure random salt.
    ///
    /// - Returns: 32 bytes of random data.
    static func generateSalt() -> Data {
        var salt = Data(count: saltLength)
        salt.withUnsafeMutableBytes { buffer in
            _ = SecRandomCopyBytes(kSecRandomDefault, saltLength, buffer.baseAddress!)
        }
        return salt
    }
}
