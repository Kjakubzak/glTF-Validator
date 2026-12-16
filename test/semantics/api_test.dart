// Copyright 2026 The Khronos Group Inc.
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:gltf/gltf.dart';
import 'package:gltf/khr_character_semantics.dart';
import 'package:test/test.dart';

void main() {
  const path = 'test/semantics/data/SC-Body.glb';

  test('buildCharacterSemantics works without the CLI', () async {
    final reader = GltfReader.filename(File(path).openRead(), path);
    final result = await reader.read();
    final semantics = buildCharacterSemantics(result, reader.context,
        fileName: 'SC-Body.glb');
    expect(semantics['schema'], kCharacterSemanticsSchema);
    expect(semantics['specRevision'], kCharacterSpecRevision);
    expect(semantics['tool'], 'validator');
    expect((semantics['file'] as Map)['name'], 'SC-Body.glb');

    final report = ValidationResult(Uri.parse(path), reader.context, result,
            writeTimestamp: false, semantics: true)
        .toMap();
    expect(semantics, equals(report['semantics']));
    expect(characterSemanticsText(semantics),
        contains("Camera hints: node 20 'portrait' -> node 5."));
  });

  test('buildCharacterSemanticsFromJson takes verbatim JSON', () {
    final semantics = buildCharacterSemanticsFromJson(<String, Object>{
      'asset': {'version': '2.0'},
      'extensionsUsed': ['KHR_character'],
    });
    expect((semantics['designation'] as Map)['listed'], isTrue);
    expect(semantics['issues'], isEmpty);
  });

  test('characterSpecRefUrl pins the spec revision', () {
    expect(
        characterSpecRefUrl('KHR_character:39'),
        'https://github.com/Kjakubzak/glTF/blob/'
        'd854c22fd66fab9140190823277fe36c91b4573f/extensions/2.0/Khronos/'
        'KHR_character/README.md#L39');
  });
}
