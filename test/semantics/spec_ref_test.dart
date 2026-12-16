// Copyright 2026 The Khronos Group Inc.
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:mirrors';

import 'package:gltf/gltf.dart';
import 'package:gltf/src/errors.dart';
import 'package:gltf/src/ext/KHR_character/semantics/spec_refs.dart';
import 'package:gltf/src/ext/KHR_character/semantics/summary.dart';
import 'package:test/test.dart';

const _familyCodePrefixes = ['KHR_CHARACTER_', 'KHR_NODE_CAMERA_HINT_'];

List<IssueType> _issueTypes(Type type) {
  final mirror = reflectClass(type);
  return mirror.staticMembers.keys
      .map<Object>((symbol) => mirror.getField(symbol).reflectee)
      .whereType<IssueType>()
      .toList(growable: false);
}

List<String> _familyCodes() =>
    [LinkError, SemanticError, SchemaError, DataError]
        .expand(_issueTypes)
        .map((t) => t.code)
        .where((c) => _familyCodePrefixes.any(c.startsWith))
        .toList()
      ..sort();

Future<Map<String, Object>> _report(Map<String, Object> map,
    {bool semantics = false}) async {
  final reader =
      GltfJsonReader(Stream<List<int>>.value(utf8.encode(jsonEncode(map))));
  final result = await reader.read();
  return ValidationResult(Uri.parse('legacy.gltf'), reader.context, result,
          writeTimestamp: false, semantics: semantics)
      .toMap();
}

List<Map<String, Object>> _messages(Map<String, Object> report) =>
    ((report['issues'] as Map<String, Object>)['messages'] as List)
        .cast<Map<String, Object>>();

Map<String, Object> _legacyAsset() => <String, Object>{
      'asset': {'version': '2.0'},
      'extensionsUsed': ['KHR_character', 'KHR_node_camera_hint'],
      'extensionsRequired': ['KHR_node_camera_hint'],
      'extensions': {'KHR_character': <String, Object>{}},
      'nodes': [
        {
          'extensions': {
            'KHR_node_camera_hint': {'role': 'portrait', 'targetNode': 0}
          }
        }
      ],
      'scenes': [
        {
          'nodes': [0]
        }
      ],
      'scene': 0
    };

List<SpecRef> _tableRefs() => [
      ...khrFamilySpecRefs.values,
      ...prohibitedRequiredSpecRefs.values,
      ...khrFamilySpecRefOverrides.map((o) => o.ref),
      ...hostDefinedNotes.values,
    ];

/// References cited outside the tables: by the summary's shared notes and by
/// the HTML template.
Set<String> _otherRefs() {
  final template = File('lib/src/ext/KHR_character/semantics/'
          'semantic-report.html')
      .readAsStringSync();
  return {
    'KHR_node_camera_hint:103',
    'KHR_character_expression:264',
    for (final m in RegExp('"(KHR_[A-Za-z_]+:[0-9]+)"').allMatches(template))
      m.group(1),
  }..removeAll(_tableRefs().map((r) => r.ref));
}

Map<String, Object> _vendoredLines() =>
    (jsonDecode(File('test/semantics/data/spec-lines-d854c22f.json')
            .readAsStringSync()) as Map)
        .cast<String, Object>();

void main() {
  group('specRef table', () {
    test('covers every KHR_character-family issue code', () {
      final codes = _familyCodes();
      expect(codes, isNotEmpty);
      expect(codes.where((c) => !khrFamilySpecRefs.containsKey(c)), isEmpty);
    });

    test('covers PROHIBITED_EXTENSION_REQUIRED for each hint extension', () {
      expect(prohibitedRequiredSpecRefs.keys,
          unorderedEquals(khrFamilyNotRequiredExtensions));
    });

    test('uses <ExtensionName>:<line> pinned to d854c22f', () {
      expect(kCharacterSpecRevision, 'd854c22f');
      expect(kCharacterSpecCommit, startsWith(kCharacterSpecRevision));
      final all = [
        ...khrFamilySpecRefs.values,
        ...prohibitedRequiredSpecRefs.values,
        ...khrFamilySpecRefOverrides.map((o) => o.ref),
      ];
      for (final ref in all) {
        expect(ref.ref, matches(RegExp(r'^KHR_[A-Za-z_]+:[1-9][0-9]*$')));
        expect(khrFamilyExtensions, contains(ref.extension));
        expect(ref.quote, isNotEmpty);
        expect(
            characterSpecRefUrl(ref.ref),
            'https://github.com/Kjakubzak/glTF/blob/$kCharacterSpecCommit/extensions/'
            '2.0/Khronos/${ref.extension}/README.md#L${ref.line}');
      }
    });

    test('every cited line is vendored and holds its quote', () {
      final vendored = _vendoredLines();
      expect(vendored['revision'], kCharacterSpecCommit);
      final lines = (vendored['lines'] as Map).cast<String, String>();
      for (final ref in _tableRefs()) {
        expect(lines, contains(ref.ref));
        expect(lines[ref.ref], contains(ref.quote), reason: ref.ref);
      }
      for (final ref in _otherRefs()) {
        expect(lines, contains(ref), reason: ref);
      }
      expect(lines.keys.toSet(),
          {..._tableRefs().map((r) => r.ref), ..._otherRefs()});
    });

    final specDir = Platform.environment['KHR_SPEC_DIR'];
    test('vendored lines equal the pinned spec', () {
      (_vendoredLines()['lines'] as Map)
          .cast<String, String>()
          .forEach((ref, text) {
        final colon = ref.lastIndexOf(':');
        final file = File('$specDir/${ref.substring(0, colon)}/README.md')
            .readAsLinesSync();
        final line = int.parse(ref.substring(colon + 1));
        expect(line, lessThanOrEqualTo(file.length), reason: ref);
        expect(file[line - 1], text, reason: ref);
      });
    },
        skip: specDir == null
            ? 'Set KHR_SPEC_DIR to the extensions/2.0/Khronos folder of the '
                'spec at d854c22f to compare the vendored lines with it.'
            : false);
  });

  group('specRef in the JSON report', () {
    test('is absent by default', () async {
      final messages = _messages(await _report(_legacyAsset()));
      expect(messages.map((m) => m['code']),
          containsAll(<String>['KHR_CHARACTER_LEGACY_OBJECT']));
      expect(messages.where((m) => m.containsKey('specRef')), isEmpty);
    });

    test('is present for family codes in semantics mode', () async {
      final messages =
          _messages(await _report(_legacyAsset(), semantics: true));
      Map<String, Object> byCode(String code) =>
          messages.firstWhere((m) => m['code'] == code);
      expect(
          byCode('KHR_CHARACTER_LEGACY_OBJECT')['specRef'], 'KHR_character:39');
      expect(byCode('KHR_NODE_CAMERA_HINT_SELF_REFERENCE')['specRef'],
          'KHR_node_camera_hint:68');
      expect(byCode('PROHIBITED_EXTENSION_REQUIRED')['specRef'],
          'KHR_node_camera_hint:31');
      for (final m in messages) {
        final code = m['code'] as String;
        if (!_familyCodePrefixes.any(code.startsWith) &&
            code != 'PROHIBITED_EXTENSION_REQUIRED') {
          expect(m.containsKey('specRef'), isFalse, reason: code);
        }
      }
    });

    test('picks the derived extension that owns the channel', () {
      Issue issue(String pointer) =>
          Issue(LinkError.khrCharacterInvalidExpressionTarget, const <Object>[],
              pointer: pointer);
      const base = '/extensions/KHR_character_expression/expressions/0'
          '/extensions';
      expect(
          characterSpecRefFor(
              issue('$base/KHR_character_expression_joint/channels/0')),
          'KHR_character_expression_joint:75');
      expect(
          characterSpecRefFor(
              issue('$base/KHR_character_expression_morphtarget/channels/0')),
          'KHR_character_expression_morphtarget:75');
    });

    test('cites the derived-extension rule for unknown entry extensions',
        () async {
      final map = (jsonDecode(
              File('test/ext/KHR_character/data/valid_complete.gltf')
                  .readAsStringSync()) as Map)
          .cast<String, Object>();
      (map['extensionsUsed'] as List).add('ACME_extra');
      final entry = (((map['extensions'] as Map)['KHR_character_expression']
          as Map)['expressions'] as List)[0] as Map;
      (entry['extensions'] as Map)['ACME_extra'] = <String, Object>{};
      final incomplete = _messages(await _report(map, semantics: true))
          .where((m) =>
              m['code'] == 'KHR_CHARACTER_EXPRESSION_VALIDATION_INCOMPLETE')
          .toList();
      expect(incomplete, hasLength(1));
      expect(incomplete.single['pointer'],
          '/extensions/KHR_character_expression/expressions/0/extensions');
      expect(incomplete.single['specRef'], 'KHR_character_expression:256');
    });

    test('cites the unsupported-target rule for target issues', () {
      final issue = Issue(LinkError.khrCharacterExpressionValidationIncomplete,
          const <Object>[],
          pointer: '/animations/0/channels/2/target');
      expect(characterSpecRefFor(issue), 'KHR_character_expression:207');
      final resources = Issue(
          LinkError.khrCharacterExpressionValidationIncomplete,
          const <Object>[],
          pointer: '/animations/0/samplers/0');
      expect(characterSpecRefFor(resources), 'KHR_character_expression:205');
    });

    test('cites the matrix rule for translation on a matrix node', () async {
      final map = (jsonDecode(
              File('test/ext/KHR_character/data/valid_complete.gltf')
                  .readAsStringSync()) as Map)
          .cast<String, Object>();
      final channel =
          ((map['animations'] as List)[0] as Map)['channels'] as List;
      channel[0] = <String, Object>{
        'sampler': 0,
        'target': {
          'path': 'pointer',
          'extensions': {
            'KHR_animation_pointer': {'pointer': '/nodes/1/translation'}
          }
        }
      };
      ((map['nodes'] as List)[1] as Map)['matrix'] = <num>[
        1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 //
      ];
      final refs = _messages(await _report(map, semantics: true))
          .where((m) =>
              m['code'] == 'KHR_CHARACTER_EXPRESSION_NON_CONCRETE_TARGET')
          .map((m) => m['specRef'])
          .toList();
      expect(refs, ['KHR_character_expression:161']);
      final general = Issue(
          LinkError.khrCharacterExpressionNonConcreteTarget, const <Object>[],
          pointer: '/animations/0/channels/0/target');
      expect(characterSpecRefFor(general), 'KHR_character_expression:159');
    });

    test('is not added for prohibited non-family extensions', () {
      final issue = Issue(SemanticError.prohibitedExtensionRequired,
          const <Object>['EXT_other'],
          pointer: '/extensionsRequired/0');
      expect(characterSpecRefFor(issue), isNull);
    });
  });
}
