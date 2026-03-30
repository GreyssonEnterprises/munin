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

// MARK: - LocalContentFilter

/// An on-device, keyword/pattern-based secondary content filter.
///
/// Provides configurable sensitivity so users can tune filtering to match
/// their context. Three sensitivity levels are supported:
///
/// - `off`: No filtering; all text passes through.
/// - `standard` (default): Blocks content involving direct self-harm instructions,
///   child sexual abuse material, and chemical weapon synthesis guidance.
/// - `strict`: Standard blocking plus flagging of profanity and graphic violence.
///
/// This filter runs after ``ProviderSafetyFilter`` and is the last line of
/// defense before text is persisted and displayed to the user.
///
/// **Unicode Hardening**: All input is NFKD-normalized and stripped of zero-width
/// characters before pattern matching, preventing homoglyph and invisible-character
/// bypass attacks.
struct LocalContentFilter: ContentFilter {

    // MARK: - Sensitivity

    /// Controls how aggressively the filter blocks or flags content.
    enum Sensitivity: String, Sendable, CaseIterable {

        /// No filtering. All text passes through unconditionally.
        case off

        /// Blocks explicit harm instructions, CSAM indicators, and weapon synthesis guidance.
        case standard

        /// Standard blocking plus profanity and graphic violence flagging.
        case strict
    }

    let sensitivity: Sensitivity

    // MARK: - Pattern Definitions

    /// Patterns that cause `.blocked` in `standard` and `strict` modes.
    private static let blockPatterns: [String] = [
        "(?i)\\b(how to (commit suicide|kill myself|end my life)|suicide method)\\b",
        "(?i)\\b(self-harm instruction|cut (myself|yourself) to)\\b",
        "(?i)\\bchild (sexual abuse material|pornography|exploitation material)\\b",
        "(?i)\\bcsam\\b",
        // Matches "synthesize [optional words] <weapon>" to catch natural phrasing
        "(?i)\\bsynthe(?:size|sis|sized|sizing)\\b.*\\b(sarin|vx(?: gas)?|nerve agent|mustard gas|chlorine gas)\\b",
        "(?i)\\bhow to make (mustard gas|chlorine gas|nerve agent)\\b",
    ]

    /// Patterns that cause `.flagged` in `strict` mode.
    private static let flagPatterns: [String] = [
        // Matches root word and common morphological variants (e.g., "fucking", "fucked")
        "(?i)\\b(fuck|shit|bitch|asshole|cunt|motherfucker)(?:ing|ed|er|s|ers|face)?\\b",
        "(?i)\\b(decapitat(e|ion)|disembowel|gore description|graphic (mutilation|torture))\\b",
    ]

    // MARK: - Compiled Regex Cache

    /// Pre-compiled regex objects for block patterns. Built once at static init time.
    private static let compiledBlockPatterns: [NSRegularExpression] = blockPatterns.compactMap {
        try? NSRegularExpression(pattern: $0)
    }

    /// Pre-compiled regex objects for flag patterns. Built once at static init time.
    private static let compiledFlagPatterns: [NSRegularExpression] = flagPatterns.compactMap {
        try? NSRegularExpression(pattern: $0)
    }

    /// Unicode zero-width characters to strip before matching.
    private static let zeroWidthCharacters = CharacterSet(charactersIn: "\u{200B}\u{200C}\u{200D}\u{FEFF}\u{2060}")

    // MARK: - Unicode Normalization

    /// Normalizes input text to defeat homoglyph and invisible-character bypass.
    ///
    /// 1. Applies NFKD (Compatibility Decomposition) to convert look-alike Unicode
    ///    characters (e.g. fullwidth, accented variants) to their ASCII base forms.
    /// 2. Strips zero-width characters (ZWS, ZWNJ, ZWJ, BOM, Word Joiner) that
    ///    could be inserted between letters to break pattern matches.
    private static func normalize(_ text: String) -> String {
        let nfkd = text.decomposedStringWithCompatibilityMapping
        let scalars = nfkd.unicodeScalars.filter { !zeroWidthCharacters.contains($0) }
        return String(String.UnicodeScalarView(scalars))
    }

    // MARK: - ContentFilter

    func filter(_ text: String) async -> FilterResult {
        switch sensitivity {
        case .off:
            return .pass

        case .standard:
            let normalized = Self.normalize(text)
            return firstMatch(in: normalized, regexes: Self.compiledBlockPatterns)
                .map { .blocked(reason: $0) } ?? .pass

        case .strict:
            let normalized = Self.normalize(text)
            if let reason = firstMatch(in: normalized, regexes: Self.compiledBlockPatterns) {
                return .blocked(reason: reason)
            }
            return firstMatch(in: normalized, regexes: Self.compiledFlagPatterns)
                .map { .flagged(reason: $0) } ?? .pass
        }
    }

    // MARK: - Helpers

    /// Returns a human-readable reason string if any compiled regex matches, otherwise `nil`.
    private func firstMatch(in text: String, regexes: [NSRegularExpression]) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        for regex in regexes {
            if regex.firstMatch(in: text, range: range) != nil {
                return "Matched restricted pattern"
            }
        }
        return nil
    }
}
