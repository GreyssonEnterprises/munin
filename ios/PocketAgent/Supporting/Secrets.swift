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

import Foundation
import LocalAuthentication
import Security

// MARK: - KeychainError

/// Errors that can occur during Keychain operations.
enum KeychainError: LocalizedError {
    case unexpectedStatus(OSStatus)
    case dataConversionError

    var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            return "Keychain operation failed with status: \(status)"
        case .dataConversionError:
            return "Failed to convert data to/from String"
        }
    }
}

// MARK: - Secrets

/// A thin wrapper around the iOS Keychain for storing API keys and secrets.
///
/// All operations use the generic password item class with the service
/// identifier `com.pocketagent.keys`.
enum Secrets {

    private static let service = "com.pocketagent.keys"

    // MARK: - Save

    /// Saves (or overwrites) a string value for the given key in the Keychain.
    ///
    /// - Parameters:
    ///   - key:                The account identifier under which to store the value.
    ///   - value:              The string to persist securely.
    ///   - biometricProtected: If `true`, the item requires biometric authentication
    ///                         (Face ID / Touch ID) to read. The device must have a
    ///                         passcode enrolled; items are invalidated if biometrics change.
    /// - Throws: ``KeychainError`` on failure.
    static func save(key: String, value: String, biometricProtected: Bool = false) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.dataConversionError
        }

        // Overwrite any pre-existing item to avoid errSecDuplicateItem.
        try? delete(key: key)

        var query: [CFString: Any] = [
            kSecClass:       kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key,
            kSecValueData:   data,
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        if biometricProtected {
            var cfError: Unmanaged<CFError>?
            guard let access = SecAccessControlCreateWithFlags(
                kCFAllocatorDefault,
                kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
                .biometryCurrentSet,
                &cfError
            ) else {
                throw KeychainError.dataConversionError
            }
            // kSecAttrAccessControl and kSecAttrAccessible are mutually exclusive.
            // The access control object already encodes kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly.
            query.removeValue(forKey: kSecAttrAccessible)
            query[kSecAttrAccessControl] = access
        }

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    // MARK: - Load

    /// Loads the string value for the given key from the Keychain.
    ///
    /// - Parameters:
    ///   - key:    The account identifier to look up.
    ///   - prompt: If non-nil, an `LAContext` is created with this localised reason string
    ///             and attached to the query. The system will present a biometric prompt
    ///             when the item requires authentication.
    /// - Returns: The stored string, or `nil` if the key does not exist.
    /// - Throws: ``KeychainError`` on failure (other than item-not-found).
    static func load(key: String, prompt: String? = nil) throws -> String? {
        var query: [CFString: Any] = [
            kSecClass:       kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key,
            kSecReturnData:  true,
            kSecMatchLimit:  kSecMatchLimitOne
        ]

        if let prompt {
            let context = LAContext()
            context.localizedReason = prompt
            query[kSecUseAuthenticationContext] = context
        }

        var item: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        switch status {
        case errSecSuccess:
            guard let data = item as? Data,
                  let string = String(data: data, encoding: .utf8) else {
                throw KeychainError.dataConversionError
            }
            return string
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }

    // MARK: - Delete

    /// Deletes the item for the given key from the Keychain.
    ///
    /// Succeeds silently when the key does not exist.
    ///
    /// - Parameter key: The account identifier to remove.
    /// - Throws: ``KeychainError`` on unexpected failure.
    static func delete(key: String) throws {
        let query: [CFString: Any] = [
            kSecClass:       kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}
