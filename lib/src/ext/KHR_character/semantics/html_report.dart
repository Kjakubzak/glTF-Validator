// Copyright 2026 The Khronos Group Inc.
//
// SPDX-License-Identifier: Apache-2.0

/// Renders the KHR_character semantic report (X-2) as one offline HTML page.
library gltf.khr_character.semantics.html_report;

import 'dart:convert';

import 'package:gltf/src/ext/KHR_character/semantics/semantic_report_assets.g.dart';
import 'package:gltf/src/ext/KHR_character/semantics/spec_refs.dart';
import 'package:gltf/src/ext/KHR_character/semantics/summary.dart';
import 'package:gltf/src/version.dart';

const _tokensSlot = '>@@KHR_DEBUG_TOKENS_JSON@@</script>';
const _reportSlot = '>@@KHR_SEMANTIC_REPORT_JSON@@</script>';

/// JSON that is safe inside a `<script>` element.
String _scriptJson(String json) => json
    .replaceAll('<', r'\u003c')
    .replaceAll('>', r'\u003e')
    .replaceAll('&', r'\u0026')
    .replaceAll('\u2028', r'\u2028')
    .replaceAll('\u2029', r'\u2029');

Map<String, String> _specQuotes() {
  final quotes = <String, String>{};
  void add(SpecRef ref) => quotes[ref.ref] = ref.quote;
  khrFamilySpecRefs.values.forEach(add);
  khrFamilySpecRefOverrides.map((o) => o.ref).forEach(add);
  prohibitedRequiredSpecRefs.values.forEach(add);
  hostDefinedNotes.values.forEach(add);
  return quotes;
}

/// Renders [report] as a self-contained HTML page. [report] is either a
/// validation report with a `semantics` key (`ValidationResult` in semantics
/// mode) or a bare `khr-character-semantics/1` summary. The page shows file
/// names only; the report's `uri` is reduced to its last segment.
String renderSemanticReportHtml(Map<String, Object> report) {
  final isBare = report['schema'] == kCharacterSemanticsSchema;
  final semantics =
      isBare ? report : (report['semantics'] as Map)?.cast<String, Object>();
  final file = (semantics == null ? null : semantics['file']) as Map;
  var fileName = file == null ? null : file['name'] as String;
  if (fileName == null && report['uri'] is String) {
    final segments = Uri.parse(report['uri'] as String).pathSegments;
    fileName = segments.isEmpty ? null : segments.last;
  }
  final info = report['info'] is Map ? report['info'] as Map : null;
  final data = <String, Object>{
    'file': fileName,
    'generator': 'glTF-Validator $packageVersion',
    'specBaseUrl': kCharacterSpecBaseUrl,
    'specQuotes': _specQuotes(),
    'familyExtensions': khrFamilyExtensions,
    'semantics': semantics ?? const <String, Object>{},
    'report': isBare
        ? null
        : <String, Object>{
            'validatorVersion': report['validatorVersion'],
            'mimeType': report['mimeType'],
            'issues': report['issues'],
            if (info != null)
              'info': <String, Object>{
                'version': info['version'],
                'generator': info['generator'],
              },
          },
  };
  return kSemanticReportTemplate
      .replaceFirst(
          _tokensSlot, '>${_scriptJson(kDebugTokensJson.trim())}</script>')
      .replaceFirst(_reportSlot, '>${_scriptJson(jsonEncode(data))}</script>');
}
