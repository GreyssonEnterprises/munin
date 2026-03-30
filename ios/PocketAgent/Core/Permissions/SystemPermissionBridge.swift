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

import AVFoundation
import Contacts
import CoreLocation
import EventKit
import Foundation
import Photos
import Speech
import UserNotifications

/// Bridges to iOS system permission APIs for each ``DeviceCapability``.
///
/// Checks the actual OS authorization status (Settings → Privacy) and requests
/// permission when needed. Returns ``PermissionStatus`` values that map to the
/// platform's authorization enumerations.
struct SystemPermissionBridge: Sendable {

    // MARK: - Status Check

    /// Returns the current system permission status for the given capability.
    func systemStatus(for capability: DeviceCapability) -> PermissionStatus {
        switch capability {
        case .contacts:
            return mapCNStatus(CNContactStore.authorizationStatus(for: .contacts))

        case .calendar:
            return mapEKStatus(EKEventStore.authorizationStatus(for: .event))

        case .reminders:
            return mapEKStatus(EKEventStore.authorizationStatus(for: .reminder))

        case .camera:
            return mapAVStatus(AVCaptureDevice.authorizationStatus(for: .video))

        case .photos:
            return mapPHStatus(PHPhotoLibrary.authorizationStatus(for: .readWrite))

        case .location:
            return mapCLStatus(CLLocationManager().authorizationStatus)

        case .notifications:
            // UNUserNotificationCenter requires async; return .notDetermined for synchronous check.
            return .notDetermined

        case .microphone:
            return mapAVStatus(AVCaptureDevice.authorizationStatus(for: .audio))

        case .speechRecognition:
            return mapSFStatus(SFSpeechRecognizer.authorizationStatus())
        }
    }

    // MARK: - Permission Request

    /// Requests system permission for the given capability and returns the resulting status.
    func requestSystemPermission(for capability: DeviceCapability) async -> PermissionStatus {
        switch capability {
        case .contacts:
            let store = CNContactStore()
            do {
                let granted = try await store.requestAccess(for: .contacts)
                return granted ? .allowed : .denied
            } catch {
                return .denied
            }

        case .calendar:
            let store = EKEventStore()
            do {
                let granted = try await store.requestFullAccessToEvents()
                return granted ? .allowed : .denied
            } catch {
                return .denied
            }

        case .reminders:
            let store = EKEventStore()
            do {
                let granted = try await store.requestFullAccessToReminders()
                return granted ? .allowed : .denied
            } catch {
                return .denied
            }

        case .camera:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            return granted ? .allowed : .denied

        case .photos:
            let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            return mapPHStatus(status)

        case .location:
            // CLLocationManager requires delegate-based flow; return current status.
            return systemStatus(for: .location)

        case .notifications:
            do {
                let granted = try await UNUserNotificationCenter.current()
                    .requestAuthorization(options: [.alert, .badge, .sound])
                return granted ? .allowed : .denied
            } catch {
                return .denied
            }

        case .microphone:
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            return granted ? .allowed : .denied

        case .speechRecognition:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: self.mapSFStatus(status))
                }
            }
        }
    }

    // MARK: - Status Mapping

    private func mapCNStatus(_ status: CNAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorized:    return .allowed
        case .denied:        return .denied
        case .restricted:    return .restricted
        @unknown default:    return .notDetermined
        }
    }

    private func mapEKStatus(_ status: EKAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .notDetermined:    return .notDetermined
        case .fullAccess:       return .allowed
        case .writeOnly:        return .allowed
        case .authorized:       return .allowed
        case .denied:           return .denied
        case .restricted:       return .restricted
        @unknown default:       return .notDetermined
        }
    }

    private func mapAVStatus(_ status: AVAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorized:    return .allowed
        case .denied:        return .denied
        case .restricted:    return .restricted
        @unknown default:    return .notDetermined
        }
    }

    private func mapPHStatus(_ status: PHAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorized:    return .allowed
        case .limited:       return .allowed
        case .denied:        return .denied
        case .restricted:    return .restricted
        @unknown default:    return .notDetermined
        }
    }

    private func mapCLStatus(_ status: CLAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .notDetermined:          return .notDetermined
        case .authorizedAlways:       return .allowed
        case .authorizedWhenInUse:    return .allowed
        case .denied:                 return .denied
        case .restricted:             return .restricted
        @unknown default:             return .notDetermined
        }
    }

    private func mapSFStatus(_ status: SFSpeechRecognizerAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorized:    return .allowed
        case .denied:        return .denied
        case .restricted:    return .restricted
        @unknown default:    return .notDetermined
        }
    }
}
