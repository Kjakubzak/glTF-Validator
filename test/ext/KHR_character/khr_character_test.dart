// Copyright 2026 The Khronos Group Inc.
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:gltf/gltf.dart';
import 'package:gltf/src/errors.dart';
import 'package:test/test.dart';

Future<void> main() async {
  const path = 'test/ext/KHR_character/data/valid_complete.gltf';
  const recognitionPath =
      'test/ext/KHR_character/data/invalid_recognition.gltf';
  const expressionSet = 'https://example.com/expressions/v1';
  const skeletonSet = 'https://example.com/skeleton/v1';

  Future<Map<String, Object>> loadMap() async =>
      (jsonDecode(await File(path).readAsString()) as Map)
          .cast<String, Object>();

  Future<GltfJsonReader> readMap(Map<String, Object> map,
      [Context context]) async {
    final reader = GltfJsonReader(
        Stream<List<int>>.value(utf8.encode(jsonEncode(map))), context);
    await reader.read();
    return reader;
  }

  Future<GltfJsonReader> readMapWithResources(Map<String, Object> map) async {
    final reader =
        GltfJsonReader(Stream<List<int>>.value(utf8.encode(jsonEncode(map))));
    final result = await reader.read();
    if (result?.gltf != null) {
      await ResourcesLoader(reader.context, result.gltf,
          externalBytesFetch: ([uri]) => null,
          externalStreamFetch: (uri) => null).load();
    }
    return reader;
  }

  int addFloatAccessor(
      Map<String, Object> map, List<double> values, String type, int count) {
    final data = ByteData(values.length * 4);
    for (var i = 0; i < values.length; ++i) {
      data.setFloat32(i * 4, values[i], Endian.little);
    }
    final buffers = map['buffers'] as List<Object>;
    final bufferViews = map['bufferViews'] as List<Object>;
    final accessors = map['accessors'] as List<Object>;
    final bufferIndex = buffers.length;
    final bufferViewIndex = bufferViews.length;
    buffers.add(<String, Object>{
      'byteLength': data.lengthInBytes,
      'uri':
          'data:application/octet-stream;base64,${base64Encode(data.buffer.asUint8List())}'
    });
    bufferViews.add(<String, Object>{
      'buffer': bufferIndex,
      'byteLength': data.lengthInBytes
    });
    accessors.add(<String, Object>{
      'bufferView': bufferViewIndex,
      'componentType': 5126,
      'count': count,
      'type': type
    });
    return accessors.length - 1;
  }

  int addNormalizedUnsignedByteAccessor(
      Map<String, Object> map, List<int> values, String type, int count) {
    final buffers = map['buffers'] as List<Object>;
    final bufferViews = map['bufferViews'] as List<Object>;
    final accessors = map['accessors'] as List<Object>;
    final bufferIndex = buffers.length;
    final bufferViewIndex = bufferViews.length;
    buffers.add(<String, Object>{
      'byteLength': values.length,
      'uri': 'data:application/octet-stream;base64,${base64Encode(values)}'
    });
    bufferViews.add(
        <String, Object>{'buffer': bufferIndex, 'byteLength': values.length});
    accessors.add(<String, Object>{
      'bufferView': bufferViewIndex,
      'componentType': 5121,
      'normalized': true,
      'count': count,
      'type': type
    });
    return accessors.length - 1;
  }

  Future<List<IssueType>> issueTypes(Map<String, Object> map) async =>
      (await readMap(map)).context.issues.map((issue) => issue.type).toList();

  Map<String, Object> nodeVisibilityHint(Map<String, Object> map) {
    final nodes = map['nodes'] as List<Object>;
    final extensions =
        (nodes[2] as Map<String, Object>)['extensions'] as Map<String, Object>;
    return extensions[KHR_NODE_VISIBILITY_HINT] as Map<String, Object>;
  }

  Map<String, Object> primitiveVisibilityHint(Map<String, Object> map) {
    final mesh = (map['meshes'] as List<Object>)[0] as Map<String, Object>;
    final primitive =
        (mesh['primitives'] as List<Object>)[0] as Map<String, Object>;
    final ext = primitive['extensions'] as Map<String, Object>;
    return ext[KHR_MESH_PRIMITIVE_VISIBILITY_HINT] as Map<String, Object>;
  }

  test('complete character family has no extension support diagnostics',
      () async {
    final reader = GltfJsonReader(File(path).openRead());
    final result = await reader.read();

    expect(result.gltf, isNotNull);
    expect(
        reader.context.issues.where((issue) =>
            issue.type == LinkError.unsupportedExtension ||
            issue.type == LinkError.incompleteExtensionSupport),
        isEmpty);
    expect(reader.context.errors, isEmpty);

    expect(result.gltf.extensionsUsed, contains(KHR_CHARACTER));
    expect(result.gltf.extensions.containsKey(KHR_CHARACTER), isFalse);

    final expressions = result.gltf.extensions[KHR_CHARACTER_EXPRESSION]
        as KhrCharacterExpression;
    final entry = expressions.expressions[0];
    expect(entry.animation, same(result.gltf.animations[0]));
    expect(entry.extensions[KHR_CHARACTER_EXPRESSION_JOINT],
        isA<KhrCharacterExpressionJoint>());
    expect(entry.extensions[KHR_CHARACTER_EXPRESSION_MORPHTARGET],
        isA<KhrCharacterExpressionMorphTarget>());
    expect(entry.extensions[KHR_CHARACTER_EXPRESSION_TEXTURE_TRANSFORM],
        isA<KhrCharacterExpressionTextureTransform>());
    expect(entry.extensions[KHR_CHARACTER_EXPRESSION_SUPPRESSION],
        isA<KhrCharacterExpressionSuppression>());
    final mask = entry.extensions[KHR_CHARACTER_EXPRESSION_SUPPRESSION]
        as KhrCharacterExpressionSuppression;
    expect(mask.suppressions[0].target, same(entry));
    expect(mask.suppressions[0].name, 'Soft block');
    final mapping = result.gltf.extensions[KHR_CHARACTER_EXPRESSION_MAPPING]
        as KhrCharacterExpressionMapping;
    expect(mapping.expressionSetMappings[expressionSet]['Smile'][0].source,
        same(entry));
    expect(mapping.expressionSetMappings[expressionSet]['Smile'][0].name,
        'customSmile');
    final skeleton = result.gltf.extensions[KHR_CHARACTER_SKELETON_MAPPING]
        as KhrCharacterSkeletonMapping;
    expect(skeleton.skeletalRigMappings[skeletonSet]['joint'].node,
        same(result.gltf.nodes[1]));
    expect(skeleton.skeletalRigMappings[skeletonSet]['joint'].name, 'Joint');
    expect(result.gltf.animations[1].extensions[KHR_CHARACTER_REFERENCE_POSE],
        isA<KhrCharacterReferencePose>());
    expect(result.gltf.nodes[0].extensions[KHR_NODE_CAMERA_HINT],
        isA<KhrNodeCameraHint>());
    expect(result.gltf.nodes[1].extensions[KHR_NODE_LOOKAT_TARGET],
        isA<KhrNodeLookAtTarget>());
    expect(result.gltf.nodes[2].extensions[KHR_NODE_VISIBILITY_HINT],
        isA<KhrNodeVisibilityHint>());
    final nodeHint = result.gltf.nodes[2].extensions[KHR_NODE_VISIBILITY_HINT]
        as KhrNodeVisibilityHint;
    expect(nodeHint.roles, <String>['third_person', 'CUSTOM_view']);
    expect(
        result.gltf.meshes[0].primitives[0]
            .extensions[KHR_MESH_PRIMITIVE_VISIBILITY_HINT],
        isA<KhrMeshPrimitiveVisibilityHint>());
  });

  test('invalid character assets emit a character-specific diagnostic',
      () async {
    final reader = GltfJsonReader(File(recognitionPath).openRead());
    await reader.read();

    expect(reader.context.issues.map((issue) => issue.type),
        contains(LinkError.khrCharacterExpressionNonConcreteTarget));
  });

  test('character has no XMP dependency', () async {
    final map = await loadMap();
    final reader = await readMap(map);
    expect(
        reader.context.issues
            .where((issue) => issue.type == SchemaError.unsatisfiedDependency),
        isEmpty);
  });

  test('expression channels resolve against the selected animation', () async {
    final map = await loadMap();
    (map['animations'] as List<Object>).add(<String, Object>{
      'channels': <Object>[
        <String, Object>{
          'sampler': 0,
          'target': <String, Object>{'node': 2, 'path': 'weights'}
        }
      ],
      'samplers': <Object>[
        <String, Object>{'input': 0, 'output': 4}
      ]
    });
    final extensions = map['extensions'] as Map<String, Object>;
    final expressionRoot =
        extensions[KHR_CHARACTER_EXPRESSION] as Map<String, Object>;
    final expressions = expressionRoot['expressions'] as List<Object>;
    (expressions[0] as Map<String, Object>)['animation'] = 2;
    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(LinkError.khrCharacterInvalidExpressionTarget));
  });

  test('camera hints cannot target their containing node', () async {
    final map = await loadMap();
    final nodes = map['nodes'] as List<Object>;
    final node = nodes[0] as Map<String, Object>;
    final extensions = node['extensions'] as Map<String, Object>;
    (extensions[KHR_NODE_CAMERA_HINT] as Map<String, Object>)['targetNode'] = 0;
    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(LinkError.khrNodeCameraHintSelfReference));
  });

  test('passive camera hints cannot be required', () async {
    final map = await loadMap();
    map['extensionsRequired'] = <Object>[KHR_NODE_CAMERA_HINT];

    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(SemanticError.prohibitedExtensionRequired));
  });

  test('look-at markers may be required', () async {
    final map = await loadMap();
    map['extensionsRequired'] = <Object>[KHR_NODE_LOOKAT_TARGET];
    final node = (map['nodes'] as List<Object>)[1] as Map<String, Object>;
    (node['extensions'] as Map<String, Object>)[KHR_NODE_LOOKAT_TARGET] =
        <String, Object>{};

    final reader = await readMap(map);
    expect(reader.context.errors, isEmpty);
  });

  test('visibility hints cannot be required', () async {
    final node = await loadMap();
    node['extensionsRequired'] = <Object>[KHR_NODE_VISIBILITY_HINT];
    expect(await issueTypes(node),
        contains(SemanticError.prohibitedExtensionRequired));

    final primitive = await loadMap();
    primitive['extensionsRequired'] = <Object>[
      KHR_MESH_PRIMITIVE_VISIBILITY_HINT
    ];
    expect(await issueTypes(primitive),
        contains(SemanticError.prohibitedExtensionRequired));
  });

  test('visibility hints require a roles array of distinct strings', () async {
    final hints = [nodeVisibilityHint, primitiveVisibilityHint];
    for (final hint in hints) {
      final legacy = await loadMap();
      hint(legacy).remove('roles');
      hint(legacy)['role'] = 'third_person';
      final legacyIssues = await issueTypes(legacy);
      expect(legacyIssues, contains(SchemaError.undefinedProperty));
      expect(legacyIssues, contains(SchemaError.unexpectedProperty));

      final string = await loadMap();
      hint(string)['roles'] = 'third_person';
      expect(await issueTypes(string), contains(SchemaError.typeMismatch));

      final empty = await loadMap();
      hint(empty)['roles'] = <Object>[];
      expect(await issueTypes(empty), contains(SchemaError.emptyEntity));

      final duplicate = await loadMap();
      hint(duplicate)['roles'] = <Object>['first_person', 'first_person'];
      expect(await issueTypes(duplicate),
          contains(SchemaError.arrayDuplicateElements));

      final number = await loadMap();
      hint(number)['roles'] = <Object>[1];
      expect(await issueTypes(number), contains(SchemaError.arrayTypeMismatch));

      final nullRoles = await loadMap();
      hint(nullRoles)['roles'] = null;
      expect(await issueTypes(nullRoles), contains(SchemaError.typeMismatch));

      final mixed = await loadMap();
      hint(mixed)['roles'] = <Object>['first_person', 1];
      expect(await issueTypes(mixed), contains(SchemaError.arrayTypeMismatch));

      final valid = await loadMap();
      hint(valid)['roles'] = <Object>['third_person', 'always', 'ACME_view'];
      final validReader = await readMap(valid);
      expect(validReader.context.errors, isEmpty);
      expect(validReader.context.warnings, isEmpty);
    }
  });

  test('hint roles, labels, and advisory text are nonempty', () async {
    final map = await loadMap();
    final nodes = map['nodes'] as List<Object>;
    final cameraExtensions =
        (nodes[0] as Map<String, Object>)['extensions'] as Map<String, Object>;
    (cameraExtensions[KHR_NODE_CAMERA_HINT] as Map<String, Object>)
      ..['role'] = ''
      ..['label'] = '';
    final lookAtExtensions =
        (nodes[1] as Map<String, Object>)['extensions'] as Map<String, Object>;
    (lookAtExtensions[KHR_NODE_LOOKAT_TARGET] as Map<String, Object>)['hint'] =
        '';
    final visibilityExtensions =
        (nodes[2] as Map<String, Object>)['extensions'] as Map<String, Object>;
    (visibilityExtensions[KHR_NODE_VISIBILITY_HINT] as Map<String, Object>)
      ..['roles'] = <Object>['']
      ..['label'] = '';
    final mesh = (map['meshes'] as List<Object>)[0] as Map<String, Object>;
    final primitive =
        (mesh['primitives'] as List<Object>)[0] as Map<String, Object>;
    final primitiveExtensions = primitive['extensions'] as Map<String, Object>;
    (primitiveExtensions[KHR_MESH_PRIMITIVE_VISIBILITY_HINT]
        as Map<String, Object>)
      ..['roles'] = <Object>['']
      ..['label'] = '';

    final reader = await readMap(map);
    expect(
        reader.context.issues
            .where((issue) => issue.type == SchemaError.patternMismatch),
        hasLength(7));
  });

  test('animation, skeleton, camera, and node indices resolve', () async {
    final map = await loadMap();
    final extensions = map['extensions'] as Map<String, Object>;
    final expressionRoot =
        extensions[KHR_CHARACTER_EXPRESSION] as Map<String, Object>;
    final expressions = expressionRoot['expressions'] as List<Object>;
    final entry = expressions[0] as Map<String, Object>;
    entry['animation'] = 99;
    final skeleton =
        extensions[KHR_CHARACTER_SKELETON_MAPPING] as Map<String, Object>;
    skeleton['skeletalRigMappings'] = <String, Object>{
      skeletonSet: <String, Object>{
        'joint': <String, Object>{'node': 99}
      }
    };
    final nodes = map['nodes'] as List<Object>;
    final node = nodes[0] as Map<String, Object>;
    final nodeExtensions = node['extensions'] as Map<String, Object>;
    (nodeExtensions[KHR_NODE_CAMERA_HINT] as Map<String, Object>)
      ..['camera'] = 99
      ..['targetNode'] = 99;
    final reader = await readMap(map);
    expect(
        reader.context.issues
            .where((issue) => issue.type == LinkError.unresolvedReference)
            .length,
        greaterThanOrEqualTo(4));
  });

  test('mapping and suppression expression indices must resolve', () async {
    final map = await loadMap();
    final extensions = map['extensions'] as Map<String, Object>;
    final expressionRoot =
        extensions[KHR_CHARACTER_EXPRESSION] as Map<String, Object>;
    final expressions = expressionRoot['expressions'] as List<Object>;
    final entry = expressions[0] as Map<String, Object>;
    final entryExtensions = entry['extensions'] as Map<String, Object>;
    final mask = entryExtensions[KHR_CHARACTER_EXPRESSION_SUPPRESSION]
        as Map<String, Object>;
    final masks = mask['suppressions'] as List<Object>;
    (masks[0] as Map<String, Object>)['target'] = 99;

    final mapping =
        extensions[KHR_CHARACTER_EXPRESSION_MAPPING] as Map<String, Object>;
    final sets = mapping['expressionSetMappings'] as Map<String, Object>;
    final example = sets[expressionSet] as Map<String, Object>;
    final sources = example['Smile'] as List<Object>;
    (sources[0] as Map<String, Object>)['source'] = 99;

    final reader = await readMap(map);
    expect(
        reader.context.issues
            .where((issue) => issue.type == LinkError.unresolvedReference),
        hasLength(2));
  });

  test('mapping and skeleton names are independent of referenced names',
      () async {
    final map = await loadMap();
    final extensions = map['extensions'] as Map<String, Object>;
    final mapping =
        extensions[KHR_CHARACTER_EXPRESSION_MAPPING] as Map<String, Object>;
    final sets = mapping['expressionSetMappings'] as Map<String, Object>;
    final endpoints = sets[expressionSet] as Map<String, Object>;
    ((endpoints['Smile'] as List<Object>)[0] as Map<String, Object>)['name'] =
        '';
    final skeleton =
        extensions[KHR_CHARACTER_SKELETON_MAPPING] as Map<String, Object>;
    final rigs = skeleton['skeletalRigMappings'] as Map<String, Object>;
    ((rigs[skeletonSet] as Map<String, Object>)['joint']
        as Map<String, Object>)['name'] = 'A different association name';
    (map['nodes'] as List<Object>)[1] = <String, Object>{};
    final reader = await readMap(map);
    expect(reader.context.errors, isEmpty);
    expect(reader.context.warnings, isEmpty);
  });

  test('mapping and skeleton names remain optional', () async {
    final map = await loadMap();
    final extensions = map['extensions'] as Map<String, Object>;
    final mapping =
        extensions[KHR_CHARACTER_EXPRESSION_MAPPING] as Map<String, Object>;
    final endpoints = (mapping['expressionSetMappings']
        as Map<String, Object>)[expressionSet] as Map<String, Object>;
    ((endpoints['Smile'] as List<Object>)[0] as Map<String, Object>)
        .remove('name');
    final skeleton =
        extensions[KHR_CHARACTER_SKELETON_MAPPING] as Map<String, Object>;
    final joints = (skeleton['skeletalRigMappings']
        as Map<String, Object>)[skeletonSet] as Map<String, Object>;
    (joints['joint'] as Map<String, Object>).remove('name');
    final reader = await readMap(map);
    expect(reader.context.errors, isEmpty);
  });

  test('required members and nonempty arrays are enforced', () async {
    final missingRoot = await loadMap();
    final rootExtensions = missingRoot['extensions'] as Map<String, Object>;
    (rootExtensions[KHR_CHARACTER_EXPRESSION] as Map<String, Object>)
        .remove('expressions');

    final emptyExpressions = await loadMap();
    final expressionExtensions =
        emptyExpressions['extensions'] as Map<String, Object>;
    (expressionExtensions[KHR_CHARACTER_EXPRESSION]
        as Map<String, Object>)['expressions'] = <Object>[];

    final emptyChannels = await loadMap();
    final extensions = emptyChannels['extensions'] as Map<String, Object>;
    final expressionRoot =
        extensions[KHR_CHARACTER_EXPRESSION] as Map<String, Object>;
    final expressions = expressionRoot['expressions'] as List<Object>;
    final entry = expressions[0] as Map<String, Object>;
    final entryExtensions = entry['extensions'] as Map<String, Object>;
    (entryExtensions[KHR_CHARACTER_EXPRESSION_JOINT]
        as Map<String, Object>)['channels'] = <Object>[];

    for (final map in <Map<String, Object>>[
      missingRoot,
      emptyExpressions,
      emptyChannels
    ]) {
      final reader = await readMap(map);
      expect(reader.context.errors, isNotEmpty);
    }
  });

  test('expression channel arrays require unique indices', () async {
    final map = await loadMap();
    final extensions = map['extensions'] as Map<String, Object>;
    final expressionRoot =
        extensions[KHR_CHARACTER_EXPRESSION] as Map<String, Object>;
    final expressions = expressionRoot['expressions'] as List<Object>;
    final entry = expressions[0] as Map<String, Object>;
    final entryExtensions = entry['extensions'] as Map<String, Object>;
    (entryExtensions[KHR_CHARACTER_EXPRESSION_JOINT]
        as Map<String, Object>)['channels'] = <Object>[0, 0];
    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(SchemaError.arrayDuplicateElements));
  });

  test('native expression names are nonempty and unique', () async {
    final invalid = await loadMap();
    final invalidExpressionRoot =
        (invalid['extensions'] as Map<String, Object>)[KHR_CHARACTER_EXPRESSION]
            as Map<String, Object>;
    final invalidEntry = (invalidExpressionRoot['expressions']
        as List<Object>)[0] as Map<String, Object>;
    invalidEntry['name'] = '';
    final invalidReader = await readMap(invalid);
    expect(invalidReader.context.issues.map((issue) => issue.type),
        contains(SchemaError.patternMismatch));

    final duplicate = await loadMap();
    final duplicateExpressionRoot = (duplicate['extensions']
            as Map<String, Object>)[KHR_CHARACTER_EXPRESSION]
        as Map<String, Object>;
    (duplicateExpressionRoot['expressions'] as List<Object>)
        .add(<String, Object>{'name': 'customSmile', 'animation': 0});
    final duplicateReader = await readMap(duplicate);
    expect(duplicateReader.context.issues.map((issue) => issue.type),
        contains(LinkError.khrCharacterExpressionDuplicateName));
  });

  test('every referenced expression sampler has at least two keys', () async {
    final map = await loadMap();
    final animation =
        (map['animations'] as List<Object>)[0] as Map<String, Object>;
    ((animation['samplers'] as List<Object>)[0] as Map<String, Object>)
      ..['input'] = 0
      ..['output'] = 1;

    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(LinkError.khrCharacterExpressionSamplerTooFewKeys));
  });

  test('expression channels require concrete property targets', () async {
    final map = await loadMap();
    final animation =
        (map['animations'] as List<Object>)[0] as Map<String, Object>;
    final channel =
        (animation['channels'] as List<Object>)[0] as Map<String, Object>;
    channel['target'] = <String, Object>{'path': 'translation'};

    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(LinkError.khrCharacterExpressionNonConcreteTarget));
  });

  test('bare extras pointers lack concrete mutable semantics', () async {
    final map = await loadMap();
    final node = (map['nodes'] as List<Object>)[1] as Map<String, Object>;
    node['extras'] = <String, Object>{'expressionValue': 0};
    final animation =
        (map['animations'] as List<Object>)[0] as Map<String, Object>;
    final channel =
        (animation['channels'] as List<Object>)[2] as Map<String, Object>;
    channel['target'] = <String, Object>{
      'path': 'pointer',
      'extensions': <String, Object>{
        KHR_ANIMATION_POINTER: <String, Object>{
          'pointer': '/nodes/1/extras/expressionValue'
        }
      }
    };

    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(LinkError.khrCharacterExpressionNonConcreteTarget));
  });

  test('known material pointer semantics are completely validated', () async {
    final map = await loadMap();
    final expressionRoot =
        (map['extensions'] as Map<String, Object>)[KHR_CHARACTER_EXPRESSION]
            as Map<String, Object>;
    final entry = (expressionRoot['expressions'] as List<Object>)[0]
        as Map<String, Object>;
    (entry['extensions'] as Map<String, Object>)
        .remove(KHR_CHARACTER_EXPRESSION_TEXTURE_TRANSFORM);
    final animation =
        (map['animations'] as List<Object>)[0] as Map<String, Object>;
    final channel =
        (animation['channels'] as List<Object>)[2] as Map<String, Object>;
    channel['target'] = <String, Object>{
      'path': 'pointer',
      'extensions': <String, Object>{
        KHR_ANIMATION_POINTER: <String, Object>{
          'pointer': '/materials/0/pbrMetallicRoughness/roughnessFactor'
        }
      }
    };
    ((animation['samplers'] as List<Object>)[2]
        as Map<String, Object>)['output'] = 9;

    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        isNot(contains(LinkError.khrCharacterExpressionValidationIncomplete)));
    expect(reader.context.errors, isEmpty);
  });

  test('a channel cannot occur in two typed expression classifiers', () async {
    final map = await loadMap();
    final expressionRoot =
        (map['extensions'] as Map<String, Object>)[KHR_CHARACTER_EXPRESSION]
            as Map<String, Object>;
    final entry = (expressionRoot['expressions'] as List<Object>)[0]
        as Map<String, Object>;
    final entryExtensions = entry['extensions'] as Map<String, Object>;
    (entryExtensions[KHR_CHARACTER_EXPRESSION_MORPHTARGET]
        as Map<String, Object>)['channels'] = <Object>[1, 0];

    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(LinkError.khrCharacterExpressionClassifierOverlap));
  });

  test('unclassified expression channels remain valid', () async {
    final map = await loadMap();
    final expressionRoot =
        (map['extensions'] as Map<String, Object>)[KHR_CHARACTER_EXPRESSION]
            as Map<String, Object>;
    final entry = (expressionRoot['expressions'] as List<Object>)[0]
        as Map<String, Object>;
    (entry['extensions'] as Map<String, Object>)
        .remove(KHR_CHARACTER_EXPRESSION_JOINT);

    final reader = await readMap(map);
    expect(reader.context.errors, isEmpty);
  });

  test('complete expression resources can be fully validated', () async {
    final reader = await readMapWithResources(await loadMap());
    final issues = reader.context.issues.map((issue) => issue.type);
    expect(issues,
        isNot(contains(LinkError.khrCharacterExpressionValidationIncomplete)));
    expect(reader.context.errors, isEmpty);
  });

  test('different time-zero samples do not invalidate expressions', () async {
    final map = await loadMap();
    final node = (map['nodes'] as List<Object>)[1] as Map<String, Object>;
    node['translation'] = <Object>[1, 0, 0];

    final reader = await readMapWithResources(map);
    expect(reader.context.errors, isEmpty);
    expect(reader.context.issues.map((issue) => issue.type),
        isNot(contains(LinkError.khrCharacterExpressionValidationIncomplete)));
  });

  test('opposite-sign quaternions are equivalent initial values', () async {
    final map = await loadMap();
    final animation =
        (map['animations'] as List<Object>)[0] as Map<String, Object>;
    final channel =
        (animation['channels'] as List<Object>)[0] as Map<String, Object>;
    channel['target'] = <String, Object>{'node': 1, 'path': 'rotation'};
    final output =
        addFloatAccessor(map, <double>[0, 0, 0, -1, 0, 0, 0, -1], 'VEC4', 2);
    ((animation['samplers'] as List<Object>)[0]
        as Map<String, Object>)['output'] = output;

    final reader = await readMapWithResources(map);
    expect(reader.context.errors, isEmpty);
  });

  test('cubic expression tangents remain valid', () async {
    final map = await loadMap();
    final animation =
        (map['animations'] as List<Object>)[0] as Map<String, Object>;
    final output = addFloatAccessor(
        map,
        <double>[
          100,
          100,
          100,
          0,
          0,
          0,
          100,
          100,
          100,
          100,
          100,
          100,
          0,
          0,
          0,
          100,
          100,
          100
        ],
        'VEC3',
        6);
    ((animation['samplers'] as List<Object>)[0] as Map<String, Object>)
      ..['output'] = output
      ..['interpolation'] = 'CUBICSPLINE';

    final reader = await readMapWithResources(map);
    expect(reader.context.errors, isEmpty);
  });

  test('normalized morph values need not equal authored neutral values',
      () async {
    for (final encodedValue in <int>[128, 129]) {
      final map = await loadMap();
      final node = (map['nodes'] as List<Object>)[2] as Map<String, Object>;
      node['weights'] = <Object>[0.5];
      final output = addNormalizedUnsignedByteAccessor(
          map, <int>[encodedValue, encodedValue], 'SCALAR', 2);
      final animation =
          (map['animations'] as List<Object>)[0] as Map<String, Object>;
      ((animation['samplers'] as List<Object>)[1]
          as Map<String, Object>)['output'] = output;

      final reader = await readMapWithResources(map);
      expect(reader.context.errors, isEmpty, reason: '$encodedValue');
    }
  });

  test('missing expression resources make validation incomplete', () async {
    final map = await loadMap();
    final buffer = (map['buffers'] as List<Object>)[0] as Map<String, Object>;
    buffer['uri'] = 'missing.bin';

    final reader = await readMapWithResources(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(LinkError.khrCharacterExpressionValidationIncomplete));
  });

  test('suppression ranges and open vocabularies are validated', () async {
    final map = await loadMap();
    final extensions = map['extensions'] as Map<String, Object>;
    final expressionRoot =
        extensions[KHR_CHARACTER_EXPRESSION] as Map<String, Object>;
    final expressions = expressionRoot['expressions'] as List<Object>;
    final entry = expressions[0] as Map<String, Object>;
    final entryExtensions = entry['extensions'] as Map<String, Object>;
    final mask = entryExtensions[KHR_CHARACTER_EXPRESSION_SUPPRESSION]
        as Map<String, Object>;
    final masks = mask['suppressions'] as List<Object>;
    (masks[0] as Map<String, Object>)
      ..['type'] = ''
      ..['amount'] = 1.1
      ..['threshold'] = -0.1;
    final reader = await readMap(map);
    expect(reader.context.errors.length, greaterThanOrEqualTo(3));
  });

  test('suppression custom types follow vendor extension grammar', () async {
    final map = await loadMap();
    final extensions = map['extensions'] as Map<String, Object>;
    final expressionRoot =
        extensions[KHR_CHARACTER_EXPRESSION] as Map<String, Object>;
    final expressions = expressionRoot['expressions'] as List<Object>;
    final entry = expressions[0] as Map<String, Object>;
    final entryExtensions = entry['extensions'] as Map<String, Object>;
    final mask = entryExtensions[KHR_CHARACTER_EXPRESSION_SUPPRESSION]
        as Map<String, Object>;
    final masks = mask['suppressions'] as List<Object>;
    (masks[0] as Map<String, Object>)['type'] = 'ACME_InvalidSuffix';

    final reader = await readMap(map);
    expect(
        reader.context.issues
            .where((issue) => issue.type == SchemaError.patternMismatch),
        hasLength(1));
  });

  test('suppression names are optional, independent and string-valued',
      () async {
    final map = await loadMap();
    final extensions = map['extensions'] as Map<String, Object>;
    final expressionRoot =
        extensions[KHR_CHARACTER_EXPRESSION] as Map<String, Object>;
    final expressions = expressionRoot['expressions'] as List<Object>;
    final entry = expressions[0] as Map<String, Object>;
    final entryExtensions = entry['extensions'] as Map<String, Object>;
    final mask = entryExtensions[KHR_CHARACTER_EXPRESSION_SUPPRESSION]
        as Map<String, Object>;
    final masks = mask['suppressions'] as List<Object>;
    (masks[0] as Map<String, Object>)['name'] = 'not the target name';
    final reader = await readMap(map);
    expect(reader.context.errors, isEmpty);
    expect(reader.context.warnings, isEmpty);

    (masks[0] as Map<String, Object>).remove('name');
    final unnamedReader = await readMap(map);
    expect(unnamedReader.context.errors, isEmpty);

    (masks[0] as Map<String, Object>)['name'] = 5;
    expect(await issueTypes(map), contains(SchemaError.typeMismatch));
  });

  test('suppression arrays are required and custom companions must be declared',
      () async {
    final missing = await loadMap();
    final missingExpressionRoot =
        (missing['extensions'] as Map<String, Object>)[KHR_CHARACTER_EXPRESSION]
            as Map<String, Object>;
    final missingEntry = (missingExpressionRoot['expressions']
        as List<Object>)[0] as Map<String, Object>;
    final missingEntryExtensions =
        missingEntry['extensions'] as Map<String, Object>;
    (missingEntryExtensions[KHR_CHARACTER_EXPRESSION_SUPPRESSION]
            as Map<String, Object>)
        .remove('suppressions');
    final missingReader = await readMap(missing);
    expect(missingReader.context.issues.map((issue) => issue.type),
        contains(SchemaError.undefinedProperty));

    final companion = await loadMap();
    final companionExpressionRoot = (companion['extensions']
            as Map<String, Object>)[KHR_CHARACTER_EXPRESSION]
        as Map<String, Object>;
    final companionEntry = (companionExpressionRoot['expressions']
        as List<Object>)[0] as Map<String, Object>;
    final companionEntryExtensions =
        companionEntry['extensions'] as Map<String, Object>;
    final companionMask =
        companionEntryExtensions[KHR_CHARACTER_EXPRESSION_SUPPRESSION]
            as Map<String, Object>;
    ((companionMask['suppressions'] as List<Object>)[0] as Map<String, Object>)
      ..['type'] = 'ACME_expression_suppression_curve'
      ..['extensions'] = <String, Object>{
        'ACME_expression_suppression_curve': <String, Object>{}
      };
    final companionReader = await readMap(companion);
    expect(companionReader.context.issues.map((issue) => issue.type),
        contains(LinkError.undeclaredExtension));
  });

  test('empty skeleton dictionaries are rejected', () async {
    final map = await loadMap();
    final extensions = map['extensions'] as Map<String, Object>;
    (extensions[KHR_CHARACTER_SKELETON_MAPPING]
        as Map<String, Object>)['skeletalRigMappings'] = <String, Object>{};
    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(SchemaError.emptyEntity));
  });

  test('mapping requires the sole external-input operation', () async {
    final map = await loadMap();
    final valid = await readMap(map);
    expect(valid.context.errors, isEmpty);
    final mapping = (map['extensions']
            as Map<String, Object>)[KHR_CHARACTER_EXPRESSION_MAPPING]
        as Map<String, Object>;
    mapping.remove('expressionSetMappings');
    mapping['expressionSetInputMappings'] = <String, Object>{
      expressionSet: <String, Object>{
        'Smile': <Object>[
          <String, Object>{'target': 0, 'weight': 1}
        ]
      }
    };
    final inputOnly = await readMap(map);
    expect(inputOnly.context.issues.map((issue) => issue.type),
        contains(SchemaError.undefinedProperty));
    mapping.clear();
    final absent = await readMap(map);
    expect(absent.context.issues.map((issue) => issue.type),
        contains(SchemaError.undefinedProperty));
  });

  test('mapping validates nonempty data and weights', () async {
    final map = await loadMap();
    final mapping = (map['extensions']
            as Map<String, Object>)[KHR_CHARACTER_EXPRESSION_MAPPING]
        as Map<String, Object>;
    mapping['expressionSetMappings'] = <String, Object>{
      'relative-profile': <String, Object>{
        '': <Object>[
          <String, Object>{'source': 0, 'weight': 1.1}
        ]
      }
    };

    final reader = await readMap(map);
    final issues = reader.context.issues.map((issue) => issue.type);
    expect(issues, contains(SchemaError.emptyEntity));
    expect(issues, contains(SchemaError.valueNotInRange));
  });

  test('skeleton mappings use conventional glTF index parsing', () async {
    final map = await loadMap();
    final extensions = map['extensions'] as Map<String, Object>;
    final skeleton =
        extensions[KHR_CHARACTER_SKELETON_MAPPING] as Map<String, Object>;
    skeleton['skeletalRigMappings'] = <String, Object>{
      skeletonSet: <String, Object>{
        'joint': <String, Object>{'node': 1.0}
      }
    };
    final reader = await readMap(map);
    expect(reader.context.errors, isEmpty);
  });

  test('legacy integer skeleton associations are rejected', () async {
    final map = await loadMap();
    final extensions = map['extensions'] as Map<String, Object>;
    final skeleton =
        extensions[KHR_CHARACTER_SKELETON_MAPPING] as Map<String, Object>;
    skeleton['skeletalRigMappings'] = <String, Object>{
      skeletonSet: <String, Object>{'joint': 1}
    };
    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(SchemaError.typeMismatch));
  });

  test('skeleton mappings require nonempty roles', () async {
    final map = await loadMap();
    final extensions = map['extensions'] as Map<String, Object>;
    final skeleton =
        extensions[KHR_CHARACTER_SKELETON_MAPPING] as Map<String, Object>;
    skeleton['skeletalRigMappings'] = <String, Object>{
      'relative-profile': <String, Object>{
        '': <String, Object>{'node': 1}
      }
    };

    final reader = await readMap(map);
    final issues = reader.context.issues.map((issue) => issue.type);
    expect(issues, contains(SchemaError.emptyEntity));
  });

  test('reference poses require nonempty labels and static TRS channels',
      () async {
    final map = await loadMap();
    final animations = map['animations'] as List<Object>;
    final pose = animations[1] as Map<String, Object>;
    final poseExtensions = pose['extensions'] as Map<String, Object>;
    (poseExtensions[KHR_CHARACTER_REFERENCE_POSE]
        as Map<String, Object>)['poseType'] = '';
    final channels = pose['channels'] as List<Object>;
    (channels[0] as Map<String, Object>)['target'] = <String, Object>{
      'node': 2,
      'path': 'weights'
    };
    final sampler =
        (pose['samplers'] as List<Object>)[0] as Map<String, Object>;
    sampler['interpolation'] = 'CUBICSPLINE';
    final inputIndex = sampler['input'] as int;
    ((map['accessors'] as List<Object>)[inputIndex]
        as Map<String, Object>)['count'] = 2;

    final reader = await readMap(map);
    final issues = reader.context.issues.map((issue) => issue.type);
    expect(issues, contains(LinkError.khrCharacterReferencePoseInvalidTarget));
    expect(issues, contains(LinkError.khrCharacterReferencePoseInputCount));
    expect(issues,
        contains(LinkError.khrCharacterReferencePoseInvalidInterpolation));
    expect(reader.context.errors, isNotEmpty);
  });

  test('dependent extensions require the character listing', () async {
    Iterable<Issue> characterDependency(GltfJsonReader reader) =>
        reader.context.issues.where((issue) =>
            issue.type == SchemaError.unsatisfiedDependency &&
            issue.message.contains("'$KHR_CHARACTER'"));

    final listed = await readMap(await loadMap());
    expect(characterDependency(listed), isEmpty);

    final unlisted = await loadMap();
    (unlisted['extensionsUsed'] as List<Object>).remove(KHR_CHARACTER);
    // Expression, mapping, skeleton mapping and reference pose.
    expect(characterDependency(await readMap(unlisted)), hasLength(4));

    final objectOnly = await loadMap();
    (objectOnly['extensionsUsed'] as List<Object>).remove(KHR_CHARACTER);
    (objectOnly['extensions'] as Map<String, Object>)[KHR_CHARACTER] =
        <String, Object>{};
    final objectOnlyReader = await readMap(objectOnly);
    final undeclared = objectOnlyReader.context.issues.where((issue) =>
        issue.type == LinkError.undeclaredExtension &&
        issue.pointer == '/extensions/$KHR_CHARACTER');
    expect(undeclared, hasLength(1));
    expect(characterDependency(objectOnlyReader), hasLength(4));
  });

  test('a KHR_character object is reported wherever it appears', () async {
    final root = await loadMap();
    (root['extensions'] as Map<String, Object>)[KHR_CHARACTER] =
        <String, Object>{'ignored': true};
    final rootReader = await readMap(root);
    final legacy = rootReader.context.issues
        .where((issue) => issue.type == LinkError.khrCharacterLegacyObject);
    expect(legacy, hasLength(1));
    expect(legacy.single.pointer, '/extensions/$KHR_CHARACTER');
    expect(legacy.single.type.severity, Severity.Error);
    expect(rootReader.context.errors, hasLength(1));

    final node = await loadMap();
    final nodeExtensions = ((node['nodes'] as List<Object>)[0]
        as Map<String, Object>)['extensions'] as Map<String, Object>;
    nodeExtensions[KHR_CHARACTER] = <String, Object>{};
    final nodeReader = await readMap(node);
    expect(
        nodeReader.context.issues.where((issue) =>
            issue.type == LinkError.unexpectedExtensionObject &&
            issue.pointer == '/nodes/0/extensions/$KHR_CHARACTER'),
        hasLength(1));
    expect(
        nodeReader.context.issues
            .where((issue) => issue.type == LinkError.khrCharacterLegacyObject),
        isEmpty);

    final nested = await loadMap();
    final expression =
        (nested['extensions'] as Map<String, Object>)[KHR_CHARACTER_EXPRESSION]
            as Map<String, Object>;
    expression['extensions'] = <String, Object>{
      KHR_CHARACTER: <String, Object>{}
    };
    final nestedReader = await readMap(nested);
    expect(
        nestedReader.context.issues.where((issue) =>
            issue.type == LinkError.unexpectedExtensionObject &&
            issue.pointer ==
                '/extensions/$KHR_CHARACTER_EXPRESSION/extensions/$KHR_CHARACTER'),
        hasLength(1));

    final scalar = await loadMap();
    (scalar['extensions'] as Map<String, Object>)[KHR_CHARACTER] = 5;
    final scalarReader = await readMap(scalar);
    expect(
        scalarReader.context.errors.map((issue) => issue.type),
        unorderedEquals(<IssueType>[
          SchemaError.typeMismatch,
          LinkError.khrCharacterLegacyObject
        ]));
  });

  test('texture expressions require pointer and transform declarations',
      () async {
    for (final dependency in <String>[
      KHR_ANIMATION_POINTER,
      KHR_TEXTURE_TRANSFORM
    ]) {
      final map = await loadMap();
      (map['extensionsUsed'] as List<Object>).remove(dependency);
      final reader = await readMap(map);
      expect(reader.context.issues.map((issue) => issue.type),
          contains(SchemaError.unsatisfiedDependency),
          reason: dependency);
    }
  });

  test('morph expressions accept ordinary and node pointer weight targets',
      () async {
    final ordinary = await readMap(await loadMap());
    expect(
        ordinary.context.issues.where((issue) =>
            issue.type == LinkError.khrCharacterInvalidExpressionTarget),
        isEmpty);

    final map = await loadMap();
    final animation =
        (map['animations'] as List<Object>)[0] as Map<String, Object>;
    final channels = animation['channels'] as List<Object>;
    (channels[1] as Map<String, Object>)['target'] = <String, Object>{
      'path': 'pointer',
      'extensions': <String, Object>{
        KHR_ANIMATION_POINTER: <String, Object>{'pointer': '/nodes/2/weights/0'}
      }
    };
    final pointer = await readMap(map);
    expect(
        pointer.context.issues.where((issue) =>
            issue.type == LinkError.khrCharacterInvalidExpressionTarget),
        isEmpty);
  });

  test('morph expressions reject mesh weight pointers', () async {
    final map = await loadMap();
    final animation =
        (map['animations'] as List<Object>)[0] as Map<String, Object>;
    final channels = animation['channels'] as List<Object>;
    (channels[1] as Map<String, Object>)['target'] = <String, Object>{
      'path': 'pointer',
      'extensions': <String, Object>{
        KHR_ANIMATION_POINTER: <String, Object>{
          'pointer': '/meshes/0/weights/0'
        }
      }
    };
    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(LinkError.khrCharacterInvalidExpressionTarget));
  });

  test('texture expressions require a texture-transform pointer', () async {
    final map = await loadMap();
    final animation =
        (map['animations'] as List<Object>)[0] as Map<String, Object>;
    final channels = animation['channels'] as List<Object>;
    final target =
        (channels[2] as Map<String, Object>)['target'] as Map<String, Object>;
    final targetExtensions = target['extensions'] as Map<String, Object>;
    (targetExtensions[KHR_ANIMATION_POINTER]
            as Map<String, Object>)['pointer'] =
        '/materials/0/pbrMetallicRoughness/roughnessFactor';
    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(LinkError.khrCharacterInvalidTextureExpressionPointer));
  });

  test('invalid extension locations are diagnosed', () async {
    final map = await loadMap();
    final nodes = map['nodes'] as List<Object>;
    final node = nodes[0] as Map<String, Object>;
    final extensions = node['extensions'] as Map<String, Object>;
    extensions[KHR_CHARACTER_REFERENCE_POSE] = <String, Object>{};
    final reader = await readMap(map);
    expect(reader.context.issues.map((issue) => issue.type),
        contains(LinkError.unexpectedExtensionObject));
  });
}
