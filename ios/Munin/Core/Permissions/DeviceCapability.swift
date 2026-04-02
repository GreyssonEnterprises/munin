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

/// Device capabilities that tools can request access to.
enum DeviceCapability: String, CaseIterable, Sendable, Codable {
    case calendar, reminders, contacts, camera, photos, location, notifications,
         microphone, speechRecognition

    var displayName: String {
        switch self {
        case .calendar: return "Calendar"
        case .reminders: return "Reminders"
        case .contacts: return "Contacts"
        case .camera: return "Camera"
        case .photos: return "Photo Library"
        case .location: return "Location"
        case .notifications:       return "Notifications"
        case .microphone:          return "Microphone"
        case .speechRecognition:   return "Speech Recognition"
        }
    }

    var explanation: String {
        switch self {
        case .calendar: return "Access your calendar to view and create events"
        case .reminders: return "Access your reminders to create and manage tasks"
        case .contacts: return "Access your contacts to find people and phone numbers"
        case .camera: return "Use the camera to take photos for analysis"
        case .photos: return "Access your photo library to select images"
        case .location: return "Access your location for location-aware features"
        case .notifications:     return "Send you notifications for scheduled tasks"
        case .microphone:        return "Access the microphone for voice input"
        case .speechRecognition: return "Convert your speech to text for voice commands"
        }
    }

    var systemImage: String {
        switch self {
        case .calendar: return "calendar"
        case .reminders: return "checklist"
        case .contacts: return "person.crop.circle"
        case .camera: return "camera"
        case .photos: return "photo.on.rectangle"
        case .location: return "location"
        case .notifications:     return "bell"
        case .microphone:        return "mic.fill"
        case .speechRecognition: return "waveform"
        }
    }
}
