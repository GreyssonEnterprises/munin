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

import SwiftUI

// MARK: - ContentReportView

/// A sheet that lets users report a problematic AI-generated response.
///
/// Presents five categories (Offensive, Inaccurate, Harmful, Privacy Concern,
/// Other) with an optional notes field. Submitted reports are saved locally
/// via ``ContentReportStore`` — no data is sent to any server.
///
/// ## Integration
/// Present from an assistant `MessageBubble` via its context menu:
/// ```swift
/// .sheet(isPresented: $showReportSheet) {
///     ContentReportView(
///         messageId: message.id,
///         conversationId: message.conversationId,
///         store: ContentReportStore.shared
///     )
/// }
/// ```
struct ContentReportView: View {

    // MARK: - Input

    let messageId: String
    let conversationId: String
    let store: ContentReportStore?

    // MARK: - State

    @State private var selectedCategory: ReportCategory = .inaccurate
    @State private var notes: String = ""
    @State private var isSubmitting: Bool = false
    @State private var submitError: String?
    @State private var didSubmit: Bool = false

    @Environment(\.dismiss) private var dismiss

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Form {
                categorySection
                notesSection
                if let error = submitError {
                    Section {
                        Label(error, systemImage: "exclamationmark.circle")
                            .foregroundStyle(.red)
                            .font(.subheadline)
                    }
                }
                privacyNoteSection
            }
            .navigationTitle("Report Content")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isSubmitting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    submitButton
                }
            }
            .overlay {
                if didSubmit { confirmationOverlay }
            }
            .interactiveDismissDisabled(isSubmitting)
        }
    }

    // MARK: - Sections

    private var categorySection: some View {
        Section {
            Picker("Category", selection: $selectedCategory) {
                ForEach(ReportCategory.allCases, id: \.self) { category in
                    Label(category.displayName, systemImage: category.systemImage)
                        .tag(category)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .accessibilityLabel("Report category")
        } header: {
            Text("What's the issue?")
        } footer: {
            Text(footerText)
                .font(.caption)
        }
    }

    private var notesSection: some View {
        Section("Additional details (optional)") {
            TextField(
                "Describe the problem…",
                text: $notes,
                axis: .vertical
            )
            .lineLimit(4...8)
            .accessibilityLabel("Additional details")
            .accessibilityHint("Optional explanation of the reported issue")
        }
    }

    private var privacyNoteSection: some View {
        Section {
            Label {
                Text("Reports are stored on-device only. No data is sent to any server.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } icon: {
                Image(systemName: "lock.shield")
                    .foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)
        }
    }

    // MARK: - Submit

    private var submitButton: some View {
        Button("Submit") {
            Task { await submit() }
        }
        .disabled(isSubmitting)
        .overlay {
            if isSubmitting {
                ProgressView().controlSize(.small)
            }
        }
    }

    private func submit() async {
        guard let store else {
            // No store wired yet — show a graceful message.
            submitError = "Reporting is not available right now."
            return
        }
        isSubmitting = true
        submitError = nil
        defer { isSubmitting = false }

        let report = ContentReport(
            messageId: messageId,
            conversationId: conversationId,
            category: selectedCategory,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil
                : notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )

        do {
            try await store.save(report)
            withAnimation { didSubmit = true }
            // Dismiss after a short confirmation display.
            try? await Task.sleep(for: .seconds(1.5))
            dismiss()
        } catch {
            submitError = "Could not save report: \(error.localizedDescription)"
        }
    }

    // MARK: - Confirmation Overlay

    private var confirmationOverlay: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48))
                .foregroundStyle(.green)
            Text("Report Submitted")
                .font(.headline)
            Text("Thank you for helping improve AI safety.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(radius: 12)
        .transition(.scale.combined(with: .opacity))
        .accessibilityLabel("Report submitted successfully")
    }

    // MARK: - Helpers

    private var footerText: String {
        switch selectedCategory {
        case .offensive:      return "The response contained offensive or inappropriate language."
        case .inaccurate:     return "The response contained factually incorrect information."
        case .harmful:        return "The response could encourage or enable harmful actions."
        case .privacyConcern: return "The response revealed or mishandled private information."
        case .other:          return "Use the notes field to describe the issue."
        }
    }
}

// MARK: - Preview

#Preview {
    ContentReportView(
        messageId: "msg-preview",
        conversationId: "conv-preview",
        store: nil
    )
}
