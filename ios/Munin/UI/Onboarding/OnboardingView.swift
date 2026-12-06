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

// MARK: - OnboardingView

/// First-launch onboarding UI driven by ``OnboardingViewModel``.
struct OnboardingView: View {
    @Bindable var viewModel: OnboardingViewModel

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                ProgressView(value: viewModel.progress)
                    .padding(.horizontal)

                Group {
                    switch viewModel.currentPage {
                    case .welcome:
                        page(
                            title: "Welcome to Munin",
                            subtitle: "Your on-device AI agent runtime."
                        )
                    case .providerPicker:
                        VStack(spacing: 16) {
                            page(
                                title: "Choose a provider",
                                subtitle: "Connect the LLM you want Munin to use."
                            )
                            Picker("Provider", selection: $viewModel.selectedProvider) {
                                ForEach(ProviderType.allCases, id: \.self) { type in
                                    Text(type.displayName).tag(type)
                                }
                            }
                            .pickerStyle(.segmented)
                            .padding(.horizontal)
                        }
                    case .apiKeyEntry:
                        VStack(spacing: 16) {
                            page(
                                title: "API key",
                                subtitle: "Stored in the Keychain on this device."
                            )
                            SecureField("API key", text: $viewModel.apiKey)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(.horizontal)
                        }
                    case .personality:
                        page(
                            title: "Personality",
                            subtitle: "You can tune tone and behavior later in Settings."
                        )
                    case .firstPrompt:
                        page(
                            title: "You're ready",
                            subtitle: "Ask Munin anything to get started."
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack {
                    if !viewModel.isFirstPage {
                        Button("Skip") { viewModel.skip() }
                    }
                    Spacer()
                    if viewModel.isLastPage {
                        Button("Get Started") { viewModel.saveAndComplete() }
                            .buttonStyle(.borderedProminent)
                    } else {
                        Button("Continue") { viewModel.advance() }
                            .buttonStyle(.borderedProminent)
                            .disabled(!viewModel.canAdvance)
                    }
                }
                .padding()
            }
            .navigationTitle("Setup")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func page(title: String, subtitle: String) -> some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }
}
