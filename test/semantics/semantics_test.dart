// Copyright 2026 The Khronos Group Inc.
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:gltf/cmd_line.dart' as cmd_line;
import 'package:gltf/gltf.dart';
import 'package:gltf/src/ext/KHR_character/semantics/summary.dart';
import 'package:test/test.dart';

const _data = 'test/semantics/data';
const _goldens = 'test/semantics/goldens';

/// Golden keys a tool may fill differently (X-1 README).
const _ignoredKeys = ['tool', 'toolVersion', 'file', 'derived', 'policy'];

Future<Map<String, Object>> _validate(String path,
    {bool semantics = true}) async {
  final reader = GltfReader.filename(File(path).openRead(), path);
  final result = await reader.read();
  final validation = ValidationResult(Uri.parse(path), reader.context, result,
      writeTimestamp: false, semantics: semantics);
  if (result?.gltf != null) {
    await ResourcesLoader(reader.context, result.gltf,
        externalBytesFetch: ([uri]) => uri == null ? result.buffer : null,
        externalStreamFetch: (uri) => null).load();
  }
  return validation.toMap();
}

Future<Map<String, Object>> _validateMap(Map<String, Object> map) async {
  final reader =
      GltfJsonReader(Stream<List<int>>.value(utf8.encode(jsonEncode(map))));
  final result = await reader.read();
  return ValidationResult(Uri.parse('dir/crafted.gltf'), reader.context, result,
          writeTimestamp: false, semantics: true)
      .toMap();
}

Map<String, Object> _comparable(Map<String, Object> summary) {
  final copy = Map<String, Object>.of(summary);
  _ignoredKeys.forEach(copy.remove);
  copy.remove('events');
  copy['notes'] = (copy['notes'] as List)
      .cast<Map<String, Object>>()
      .where((n) => n['tool'] != 'validator')
      .toList();
  return copy;
}

Map<String, Object> _readJson(String path) =>
    (jsonDecode(File(path).readAsStringSync()) as Map).cast<String, Object>();

Future<void> _expectGolden(String glb, String golden) async {
  final report = await _validate(glb);
  final semantics = report['semantics'] as Map<String, Object>;
  expect(semantics['tool'], 'validator');
  expect(semantics['specRevision'], 'd854c22f');
  expect((semantics['file'] as Map)['name'], glb.split('/').last);
  final expected = _comparable(_readJson(golden));
  final actual = _comparable(semantics);
  expect(actual.keys, unorderedEquals(expected.keys));
  for (final key in expected.keys) {
    expect(actual[key], equals(expected[key]), reason: key);
  }
}

Map<String, Object> _defaultViewAsset() => <String, Object>{
      'asset': {'version': '2.0'},
      'extensionsUsed': ['KHR_node_camera_hint'],
      'cameras': [
        {
          'type': 'perspective',
          'perspective': {'yfov': 0.5, 'znear': 0.1}
        }
      ],
      'nodes': [
        {
          'name': 'cam_default',
          'extensions': {
            'KHR_node_camera_hint': {'role': 'default_view', 'camera': 0}
          }
        },
        {
          'extensions': {
            'KHR_node_camera_hint': {'role': 'portrait', 'targetNode': 0}
          }
        }
      ],
      'scenes': [
        {
          'nodes': [0, 1]
        }
      ],
      'scene': 0
    };

void main() {
  group('semantics matches the X-1 goldens', () {
    for (final name in ['proxy', 'SC-FacePlus', 'SC-Body', 'VH-Primitive']) {
      test(name, () async {
        await _expectGolden(
            '$_data/$name.glb', '$_goldens/$name.semantics.json');
      });
    }

    test('valid_complete', () async {
      await _expectGolden('test/ext/KHR_character/data/valid_complete.gltf',
          '$_goldens/valid_complete.semantics.json');
    });

    final testbed = Platform.environment['KHR_TESTBED_DIR'];
    final goldens = Platform.environment['KHR_GOLDENS_DIR'];
    for (final name in ['pubchar', 'pubchar_arkit']) {
      test(name, () async {
        await _expectGolden(
            '$testbed/$name/$name.glb', '$goldens/$name.semantics.json');
      },
          timeout: const Timeout(Duration(minutes: 5)),
          skip: testbed == null || goldens == null
              ? 'Set KHR_TESTBED_DIR to the testbed SampleAssets/Characters '
                  'folder and KHR_GOLDENS_DIR to the shared goldens folder to '
                  'compare $name.'
              : false);
    }
  });

  group('semantics content', () {
    test('has every key the X-1 schema requires', () async {
      final schema = _readJson('docs/khr-character-semantics-1.schema.json');
      final semantics = (await _validate('$_data/SC-FacePlus.glb'))['semantics']
          as Map<String, Object>;
      expect(semantics.keys, containsAll(schema['required'] as List));
      expect(semantics['schema'], 'khr-character-semantics/1');
      final props = schema['properties'] as Map<String, Object>;
      for (final key in ['designation', 'animations', 'expressions']) {
        final required =
            (props[key] as Map<String, Object>)['required'] as List;
        expect((semantics[key] as Map).keys, containsAll(required),
            reason: key);
      }
      expect(semantics['derived'], isEmpty);
      expect(semantics['policy'], isEmpty);
    });

    test('says the validator is file-only', () async {
      final semantics = (await _validate('$_data/proxy.glb'))['semantics']
          as Map<String, Object>;
      final notes = (semantics['notes'] as List).cast<Map<String, Object>>();
      expect(
          notes.where((n) =>
              n['tool'] == 'validator' &&
              (n['text'] as String).startsWith('File-only')),
          hasLength(1));
    });

    test('lists family issues with specRef and marks the legacy object',
        () async {
      final report = await _validateMap(<String, Object>{
        'asset': {'version': '2.0'},
        'extensionsUsed': ['KHR_character'],
        'extensions': {'KHR_character': <String, Object>{}},
      });
      final semantics = report['semantics'] as Map<String, Object>;
      expect((semantics['designation'] as Map)['legacyObject'], isTrue);
      expect((semantics['file'] as Map)['name'], 'crafted.gltf');
      expect(semantics['issues'], [
        {
          'code': 'KHR_CHARACTER_LEGACY_OBJECT',
          'severity': 'error',
          'pointer': '/extensions/KHR_character',
          'message': 'KHR_character defines no extension object; listing it in '
              'extensionsUsed designates a character.',
          'specRef': 'KHR_character:39'
        }
      ]);
    });

    test('marks unresolved indices instead of guessing', () async {
      final map = _defaultViewAsset();
      final hint = (((map['nodes'] as List)[1] as Map)['extensions']
          as Map)['KHR_node_camera_hint'] as Map;
      hint['targetNode'] = 9;
      hint['camera'] = 4;
      final semantics =
          (await _validateMap(map))['semantics'] as Map<String, Object>;
      final cams = ((semantics['cameraHints'] as Map)['items'] as List)
          .cast<Map<String, Object>>();
      expect(cams[1]['projection'], isNull);
      expect(cams[1]['unresolved'],
          unorderedEquals(<String>['camera', 'targetNode']));
      expect(cams[0].containsKey('unresolved'), isFalse);
    });

    test('keeps its own keys when a look-at object carries the same names',
        () async {
      final semantics = (await _validateMap(<String, Object>{
        'asset': {'version': '2.0'},
        'extensionsUsed': ['KHR_node_lookat_target'],
        'nodes': [
          {'name': 'head'},
          {
            'name': 'eyes',
            'extensions': {
              'KHR_node_lookat_target': {
                'node': 0,
                'nodeName': 'head',
                'pointer': '/nodes/0',
                'hint': 'gaze'
              }
            }
          }
        ],
      }))['semantics'] as Map<String, Object>;
      final look = ((semantics['lookAtMarkers'] as Map)['items'] as List).single
          as Map<String, Object>;
      expect(look['node'], 1);
      expect(look['nodeName'], 'eyes');
      expect(look['pointer'], '/nodes/1/extensions/KHR_node_lookat_target');
      expect(look['hint'], 'gaze');
    });

    test('survives malformed family objects', () async {
      final semantics = (await _validateMap(<String, Object>{
        'asset': {'version': '2.0'},
        'extensionsUsed': ['KHR_character', 'KHR_character_expression'],
        'extensions': {
          'KHR_character_expression': {
            'expressions': [
              7,
              {'name': 3, 'animation': 'x', 'extensions': 5}
            ]
          }
        },
        'nodes': [
          {
            'extensions': {'KHR_node_camera_hint': 'portrait'}
          }
        ],
      }))['semantics'] as Map<String, Object>;
      expect((semantics['expressions'] as Map)['count'], 1);
    });
  });

  group('plain-language block', () {
    test('summarises proxy', () async {
      final semantics = (await _validate('$_data/proxy.glb'))['semantics']
          as Map<String, Object>;
      final text = characterSemanticsText(semantics);
      expect(
          text,
          allOf([
            contains('file-only: this validator runs no host'),
            contains('KHR_character: listed in extensionsUsed (listing-only); '
                'not required; no legacy object.'),
            contains('Animations: 2 = 0 expression + 1 reference pose + '
                '1 other.'),
            contains("Skeleton mapping: 'vrm1_humanoid' (28 roles)."),
            contains("Reference poses: #0 't_pose'."),
            contains('Camera hints: none.'),
          ]));
    });

    test('reads default_view as SHOULD; automatic choice only', () async {
      final semantics = (await _validateMap(_defaultViewAsset()))['semantics']
          as Map<String, Object>;
      expect(
          characterSemanticsText(semantics),
          contains("Camera hints: node 0 'default_view' (SHOULD; automatic "
              "choice only), node 1 'portrait' -> node 0."));
    });

    test('quotes file strings and escapes control characters', () async {
      final map = _defaultViewAsset();
      (((map['nodes'] as List)[1] as Map)['extensions']
          as Map)['KHR_node_camera_hint'] = <String, Object>{
        'role': 'evil\nrole\u001b[2J',
        'label': "it's"
      };
      final text = characterSemanticsText(
          (await _validateMap(map))['semantics'] as Map<String, Object>);
      expect(text, isNot(contains('\u001b')));
      expect(text, contains(r"node 1 'evil\nrole\u001b[2J'"));
      expect(text.split('\n').where((l) => l.startsWith('  Camera hints:')),
          hasLength(1));
    });

    test('escapes every file value, strings or not', () async {
      final map = _defaultViewAsset();
      (((map['nodes'] as List)[1] as Map)['extensions']
          as Map)['KHR_node_camera_hint'] = <String, Object>{
        'role': ['a\u001b[2J', 'b\u0007'],
        'targetNode': 'x\u202ey\u001b'
      };
      map['extensionsUsed'] = [
        'KHR_node_camera_hint',
        'KHR_node_lookat_target'
      ];
      ((map['nodes'] as List)[0] as Map)['extensions'] = <String, Object>{
        'KHR_node_lookat_target': {
          'hint': {'k\u001b': 'v\u202e'}
        }
      };
      final text = characterSemanticsText(
          (await _validateMap(map))['semantics'] as Map<String, Object>);
      for (final bad in ['\u001b', '\u0007', '\u202e']) {
        expect(text, isNot(contains(bad)), reason: bad.codeUnits.toString());
      }
      expect(
          text,
          contains(
              r'''node 1 ["a\u001b[2J","b\u0007"] -> node 'x\u202ey\u001b' '''
                  .trim()));
      expect(text, contains(r'node 0 ({"k\u001b":"v\u202e"})'));
    });

    test('caps and counts repeated family issues', () {
      final issues = [
        for (var i = 0; i < 30; ++i) {'code': 'KHR_CHARACTER_CODE_$i'},
        for (var i = 0; i < 5; ++i)
          {'code': 'KHR_CHARACTER_CODE_0', 'specRef': 'KHR_character:39'},
      ];
      final text = characterSemanticsText(<String, Object>{'issues': issues});
      final line = text.split('\n').firstWhere((l) => l.contains('Family'));
      expect(line, contains('KHR_CHARACTER_CODE_0 ×6'));
      expect(line, contains('+10 more'));
      expect('KHR_CHARACTER_CODE_'.allMatches(line), hasLength(20));
    });

    test('escapes set names in JSON pointers', () async {
      final semantics = (await _validateMap(<String, Object>{
        'asset': {'version': '2.0'},
        'extensionsUsed': ['KHR_character', 'KHR_character_skeleton_mapping'],
        'extensions': {
          'KHR_character_skeleton_mapping': {
            'skeletalRigMappings': {
              'a/b~c': {
                'hips': {'node': 0}
              }
            }
          }
        },
        'nodes': [<String, Object>{}],
      }))['semantics'] as Map<String, Object>;
      final set = ((semantics['skeletonMappings'] as Map)['items'] as List)
          .single as Map;
      expect(set['set'], 'a/b~c');
      expect(set['pointer'],
          '/extensions/KHR_character_skeleton_mapping/skeletalRigMappings/a~1b~0c');
    });

    test('counts expression kinds and suppressions', () async {
      final semantics = (await _validate(
              'test/ext/KHR_character/data/valid_complete.gltf'))['semantics']
          as Map<String, Object>;
      expect(
          characterSemanticsText(semantics),
          contains('Expressions: 1 (morphtarget+joint+texture_transform 1); '
              '1 suppression on 1 entry.'));
    });
  });

  group('command line', () {
    StringBuffer out;
    StringBuffer err;
    setUp(() {
      out = StringBuffer();
      err = StringBuffer();
      cmd_line.outPipe = out;
      cmd_line.errPipe = err;
    });
    tearDown(() {
      cmd_line.outPipe = stdout;
      cmd_line.errPipe = stderr;
    });

    for (final name in ['proxy', 'SC-FacePlus', 'SC-Body', 'VH-Primitive']) {
      test('without -s the report is byte-identical to before ($name)',
          () async {
        await cmd_line.run(['-o', '$_data/$name.glb']);
        expect(out.toString(),
            File('$_data/$name.glb.default-report.json').readAsStringSync());
        expect(err.toString(), isNot(contains('KHR_character')));
      });
    }

    test('-s adds the semantics key and prints the block', () async {
      await cmd_line.run(['-s', '-o', '$_data/SC-Body.glb']);
      final report = jsonDecode(out.toString()) as Map<String, Object>;
      final semantics = report['semantics'] as Map<String, Object>;
      expect(semantics['tool'], 'validator');
      expect(semantics['toolVersion'], kGltfValidatorVersion);
      expect(err.toString(),
          contains("Camera hints: node 20 'portrait' -> node 5."));
    });

    test('semantics: true in a -c config turns semantics on', () async {
      final dir = Directory.systemTemp.createTempSync('khr_config_');
      try {
        final on = File('${dir.path}/on.yaml')
          ..writeAsStringSync('semantics: true\n');
        await cmd_line.run(['-c', on.path, '-o', '$_data/SC-Body.glb']);
        final report = jsonDecode(out.toString()) as Map<String, Object>;
        expect(report, contains('semantics'));
        expect(err.toString(), contains('KHR_character semantics'));

        out.clear();
        err.clear();
        final off = File('${dir.path}/off.yaml')
          ..writeAsStringSync('semantics: false\nmax-issues: 0\n');
        await cmd_line.run(['-c', off.path, '-o', '$_data/SC-Body.glb']);
        expect(out.toString(),
            File('$_data/SC-Body.glb.default-report.json').readAsStringSync());
      } finally {
        dir.deleteSync(recursive: true);
      }
    });

    test('--semantics is the long form', () async {
      await cmd_line.run(['--semantics', '-o', '$_data/VH-Primitive.glb']);
      final report = jsonDecode(out.toString()) as Map<String, Object>;
      expect(report, contains('semantics'));
      expect(
          err.toString(),
          contains("Visibility hints: mesh 0 primitive 1 'BodyArms' "
              "['first_person']."));
    });
  });
}
