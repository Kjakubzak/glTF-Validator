// Copyright 2026 The Khronos Group Inc.
//
// SPDX-License-Identifier: Apache-2.0

/// KHR_character semantic-report mode: the `khr-character-semantics/1`
/// summary of what a file declares, spec references for KHR_character-family
/// issues, the plain-language summary printed by `gltf_validator -s`, and the
/// offline HTML page written by `gltf_validator --html`.
///
/// The summary describes the file only; the validator runs no host.
library gltf.khr_character_semantics;

export 'package:gltf/src/ext/KHR_character/semantics/html_report.dart'
    show renderSemanticReportHtml;
export 'package:gltf/src/ext/KHR_character/semantics/spec_refs.dart'
    show
        SpecRef,
        characterSpecRefEntryFor,
        characterSpecRefFor,
        characterSpecRefUrl,
        kCharacterSpecBaseUrl,
        kCharacterSpecCommit,
        kCharacterSpecRevision,
        khrFamilyExtensions;
export 'package:gltf/src/ext/KHR_character/semantics/summary.dart'
    show
        buildCharacterSemantics,
        buildCharacterSemanticsFromJson,
        characterSemanticsText,
        kCharacterSemanticsSchema;
