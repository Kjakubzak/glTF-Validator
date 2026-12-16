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

    final specDir = Platform.environment['KHR_SPEC_DIR'];
    test('each line exists in the pinned spec and holds the quoted rule', () {
      final all = [
        ...khrFamilySpecRefs.values,
        ...prohibitedRequiredSpecRefs.values,
        ...khrFamilySpecRefOverrides.map((o) => o.ref),
        ...hostDefinedNotes.values,
      ];
      for (final ref in all) {
        final lines =
            File('$specDir/${ref.extension}/README.md').readAsLinesSync();
        expect(ref.line, lessThanOrEqualTo(lines.length), reason: ref.ref);
        expect(lines[ref.line - 1], contains(ref.quote), reason: ref.ref);
      }
    },
        skip: specDir == null
            ? 'Set KHR_SPEC_DIR to the extensions/2.0/Khronos folder of the '
                'spec at d854c22f to check spec lines.'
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

    test('is not added for prohibited non-family extensions', () {
      final issue = Issue(SemanticError.prohibitedExtensionRequired,
          const <Object>['EXT_other'],
          pointer: '/extensionsRequired/0');
      expect(characterSpecRefFor(issue), isNull);
    });
  });
}
