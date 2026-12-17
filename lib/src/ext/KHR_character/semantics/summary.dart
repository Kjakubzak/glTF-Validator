// Copyright 2026 The Khronos Group Inc.
//
// SPDX-License-Identifier: Apache-2.0

/// The `khr-character-semantics/1` (X-1) summary of a glTF asset: what the
/// file declares for the KHR_character family (layer `file`) and values the
/// spec defines as a formula of the file (layer `spec-calc`).
///
/// The file and spec-calc sections follow the shared reference summariser
/// (`x1_summary.py`, vendored goldens in `test/semantics/goldens`) key for
/// key, so every tool's output can be compared with the same goldens. The
/// validator runs no host, so `derived` and `policy` stay empty.
library gltf.khr_character.semantics.summary;

import 'dart:convert';

import 'package:gltf/src/errors.dart';
import 'package:gltf/src/ext/KHR_character/semantics/spec_refs.dart';
import 'package:gltf/src/gltf_reader.dart';
import 'package:gltf/src/version.dart';

const String kCharacterSemanticsSchema = 'khr-character-semantics/1';

const _expr = 'KHR_character_expression';
const _kinds = ['morphtarget', 'joint', 'texture_transform'];

/// Host-defined reminders added to `notes` when the matching section has
/// items. Each quote is a verbatim excerpt of the cited line.
const Map<String, SpecRef> hostDefinedNotes = {
  'expressions': SpecRef(_expr, 264, 'The following remain host-defined:'),
  'expressionMappings': SpecRef('KHR_character_expression_mapping', 95,
      'The host chooses the mapping set'),
  'skeletonMappings': SpecRef('KHR_character_skeleton_mapping', 45,
      'Mapping-set selection, and the application of a mapping set'),
  'referencePoses': SpecRef('KHR_character_reference_pose', 140,
      'Choosing a tagged animation for a particular skin'),
  'cameraHints': SpecRef('KHR_node_camera_hint', 123, 'The host decides:'),
  'lookAtMarkers': SpecRef('KHR_node_lookat_target', 65, 'The host decides:'),
  'nodeVisibilityHints': SpecRef('KHR_node_visibility_hint', 49,
      "apply where the application's logic determines"),
  'primitiveVisibilityHints': SpecRef('KHR_mesh_primitive_visibility_hint', 45,
      "apply where the application's logic determines"),
};

const Map<String, String> _hostDefinedTopics = {
  'expressions': 'expression drivers, arbitration and final composition',
  'expressionMappings': 'mapping-set selection and arbitration',
  'skeletonMappings': 'skeleton mapping-set selection and use',
  'referencePoses': 'which reference pose applies to which skin',
  'cameraHints': 'camera use, selection and framing',
  'lookAtMarkers': 'what, if anything, uses a look-at marker',
  'nodeVisibilityHints': 'when first_person and third_person apply',
  'primitiveVisibilityHints':
      'when first_person and third_person apply to primitives',
};

const String kFileOnlyNote = 'File-only: the validator reads the file and '
    'runs no host; nothing here is runtime behaviour.';

Map<String, Object> _map(Object o) =>
    o is Map ? o.cast<String, Object>() : const <String, Object>{};

List<Object> _list(Object o) => o is List ? o.cast<Object>() : const <Object>[];

/// A JSON Pointer reference token (RFC 6901).
String _pointerToken(String key) =>
    key.replaceAll('~', '~0').replaceAll('/', '~1');

/// Python truthiness, which the reference summariser relies on for `or`.
bool _truthy(Object o) {
  if (o == null || o == false || o == 0 || o == '') {
    return false;
  }
  if (o is List) {
    return o.isNotEmpty;
  }
  if (o is Map) {
    return o.isNotEmpty;
  }
  return true;
}

Object _or(List<Object> values) =>
    values.firstWhere(_truthy, orElse: () => values.last);

bool _inRange(Object index, int length) =>
    index is int && index >= 0 && index < length;

/// `T = max(last(s))` over the samplers the animation's channels reference
/// (KHR_character_expression:150), read from the input accessors' `max`.
Object _duration(Map<String, Object> gltf, Map<String, Object> anim) {
  final samplers = _list(anim['samplers']);
  final accessors = _list(gltf['accessors']);
  num best;
  for (final ch in _list(anim['channels'])) {
    final s = _map(ch)['sampler'];
    if (!_inRange(s, samplers.length)) {
      return null;
    }
    final acc = _map(samplers[s as int])['input'];
    if (!_inRange(acc, accessors.length)) {
      return null;
    }
    final mx = _map(accessors[acc as int])['max'];
    if (!_truthy(mx) || mx is! List || (mx as List).first is! num) {
      return null;
    }
    final last = (mx as List).first as num;
    best = best == null || last > best ? last : best;
  }
  return best;
}

String _severity(Severity s) =>
    const ['error', 'warning', 'info', 'hint'][s.index];

bool _isFamilyIssue(Issue issue) {
  if (characterSpecRefFor(issue) != null) {
    return true;
  }
  final pointer = issue.pointer ?? '';
  return khrFamilyExtensions.any((e) => pointer.contains('/extensions/$e'));
}

Map<String, Object> _issue(Issue issue) {
  final map = <String, Object>{
    'code': issue.type.code,
    'severity': _severity(issue.severity),
    if (issue.severity != issue.type.severity)
      'defaultSeverity': _severity(issue.type.severity),
    if (issue.pointer != null) 'pointer': issue.pointer,
    'message': issue.message,
  };
  final ref = characterSpecRefFor(issue);
  if (ref != null) {
    map['specRef'] = ref;
  }
  return map;
}

/// Builds the X-1 summary for an asset read by [GltfReader]. Call it after
/// validation (and resource loading, if any) so that [context] holds every
/// issue. [fileName] should be a file name, never a path.
Map<String, Object> buildCharacterSemantics(
        GltfReaderResult result, Context context, {String fileName}) =>
    buildCharacterSemanticsFromJson(result?.json,
        fileName: fileName, issues: context?.issues ?? const <Issue>[]);

/// Builds the X-1 summary from the asset's verbatim JSON. [issues] are the
/// validator's issues; KHR_character-family ones are copied with `specRef`.
Map<String, Object> buildCharacterSemanticsFromJson(Map<String, Object> gltf,
    {String fileName,
    Iterable<Issue> issues = const [],
    String toolVersion = packageVersion}) {
  final root = gltf ?? const <String, Object>{};
  final ext = _map(root['extensions']);
  final used = _list(root['extensionsUsed']);
  final required = _list(root['extensionsRequired']);
  final nodes = _list(root['nodes']);
  final anims = _list(root['animations']);
  final cameras = _list(root['cameras']);

  final designation = <String, Object>{
    'layer': 'file',
    'pointer': '/extensionsUsed',
    'listed': used.contains('KHR_character'),
    'required': required.contains('KHR_character'),
    'legacyObject': ext.containsKey('KHR_character'),
  };

  final expressions = <Map<String, Object>>[];
  final exprAnims = <int>{};
  final entries = _list(_map(ext[_expr])['expressions']);
  for (var i = 0; i < entries.length; ++i) {
    if (entries[i] is! Map) {
      continue;
    }
    final e = _map(entries[i]);
    final es = _map(e['extensions']);
    final a = e['animation'];
    if (a is int) {
      exprAnims.add(a);
    }
    final resolved = _inRange(a, anims.length);
    final kinds = _kinds.where((k) => es.containsKey('${_expr}_$k')).toList();
    expressions.add(<String, Object>{
      'index': i,
      'name': e['name'],
      'animation': a,
      if (a != null && !resolved) 'unresolved': ['animation'],
      'kinds': kinds,
      'channels': {
        for (final k in kinds)
          k: _map(es['${_expr}_$k'])['channels'] ?? const <Object>[]
      },
      'suppressions': [
        for (final s in _list(_map(es['${_expr}_suppression'])['suppressions']))
          if (s is Map)
            <String, Object>{
              for (final k in ['target', 'type', 'amount', 'threshold'])
                if (_map(s).containsKey(k)) k: _map(s)[k]
            }
      ],
      'pointer': '/extensions/$_expr/expressions/$i',
      'specCalc': {
        'T': resolved ? _duration(root, _map(anims[a as int])) : null,
        'inputs':
            "max(last(s)) over the animation's channel samplers (accessor max)",
      },
    });
  }

  final refPoses = <Map<String, Object>>[];
  for (var i = 0; i < anims.length; ++i) {
    final a = _map(anims[i]);
    final aExt = _map(a['extensions']);
    if (aExt['KHR_character_reference_pose'] == null) {
      continue;
    }
    final rp = _map(aExt['KHR_character_reference_pose']);
    refPoses.add(<String, Object>{
      'animation': i,
      'name': a['name'],
      'poseType': rp['poseType'],
      'targetNodes': {
        for (final c in _list(a['channels']))
          if (_map(_map(c)['target'])['node'] is int)
            _map(_map(c)['target'])['node']
      }.length,
      'pointer': '/animations/$i/extensions/KHR_character_reference_pose',
    });
  }
  final rpSet = refPoses.map((p) => p['animation'] as int).toSet();
  final other = [
    for (var i = 0; i < anims.length; ++i)
      if (!exprAnims.contains(i) && !rpSet.contains(i)) i
  ];

  final mappings = <Map<String, Object>>[];
  _map(_map(ext['KHR_character_expression_mapping'])['expressionSetMappings'])
      .forEach((setName, inputs) {
    mappings.add(<String, Object>{
      'set': setName,
      'pointer': '/extensions/KHR_character_expression_mapping/'
          'expressionSetMappings/${_pointerToken(setName)}',
      'inputs': [
        for (final input in _map(inputs).entries)
          {
            'name': input.key,
            'sources': [
              for (final s in _list(input.value))
                {'expression': _map(s)['source'], 'weight': _map(s)['weight']}
            ]
          }
      ],
    });
  });

  final skeletons = <Map<String, Object>>[];
  _map(_map(ext['KHR_character_skeleton_mapping'])['skeletalRigMappings'])
      .forEach((setName, roles) {
    skeletons.add(<String, Object>{
      'set': setName,
      'pointer': '/extensions/KHR_character_skeleton_mapping/'
          'skeletalRigMappings/${_pointerToken(setName)}',
      'roles': [
        for (final role in _map(roles).entries)
          _role(role.key, _map(role.value)['node'], nodes)
      ],
    });
  });

  final cams = <Map<String, Object>>[];
  final looks = <Map<String, Object>>[];
  final nvh = <Map<String, Object>>[];
  for (var i = 0; i < nodes.length; ++i) {
    final n = _map(nodes[i]);
    final ne = _map(n['extensions']);
    if (ne.containsKey('KHR_node_camera_hint')) {
      final h = _map(ne['KHR_node_camera_hint']);
      final camera = h['camera'];
      final target = h['targetNode'];
      final unresolved = [
        if (camera != null && !_inRange(camera, cameras.length)) 'camera',
        if (target != null && !_inRange(target, nodes.length)) 'targetNode',
      ];
      cams.add(<String, Object>{
        'node': i,
        'nodeName': n['name'],
        'role': h['role'],
        'camera': camera,
        'targetNode': target,
        'label': h['label'],
        'displayName': _or([h['label'], n['name'], h['role']]),
        'nodeCamera': n['camera'],
        'projection': _inRange(camera, cameras.length)
            ? _map(cameras[camera as int])['type']
            : null,
        'pointer': '/nodes/$i/extensions/KHR_node_camera_hint',
        if (unresolved.isNotEmpty) 'unresolved': unresolved,
      });
    }
    if (ne.containsKey('KHR_node_lookat_target')) {
      looks.add(<String, Object>{
        ..._map(ne['KHR_node_lookat_target']),
        'node': i,
        'nodeName': n['name'],
        'pointer': '/nodes/$i/extensions/KHR_node_lookat_target',
      });
    }
    if (ne.containsKey('KHR_node_visibility_hint')) {
      final h = _map(ne['KHR_node_visibility_hint']);
      final roles = h['roles'] ?? const <Object>[];
      nvh.add(<String, Object>{
        'node': i,
        'nodeName': n['name'],
        'roles': roles,
        'label': h['label'],
        'displayName': _or([h['label'], n['name'], _list(roles).join(',')]),
        'pointer': '/nodes/$i/extensions/KHR_node_visibility_hint',
      });
    }
  }

  final pvh = <Map<String, Object>>[];
  final meshes = _list(root['meshes']);
  for (var m = 0; m < meshes.length; ++m) {
    final prims = _list(_map(meshes[m])['primitives']);
    for (var p = 0; p < prims.length; ++p) {
      final pe = _map(_map(prims[p])['extensions']);
      if (pe['KHR_mesh_primitive_visibility_hint'] == null) {
        continue;
      }
      final h = _map(pe['KHR_mesh_primitive_visibility_hint']);
      final roles = h['roles'] ?? const <Object>[];
      pvh.add(<String, Object>{
        'mesh': m,
        'primitive': p,
        'roles': roles,
        'label': h['label'],
        'displayName': _or([h['label'], _list(roles).join(',')]),
        'pointer': '/meshes/$m/primitives/$p/extensions/'
            'KHR_mesh_primitive_visibility_hint',
      });
    }
  }

  final notes = <Map<String, Object>>[
    if (cams.any((c) => c['role'] == 'default_view'))
      {
        'text': 'default_view is a SHOULD for automatic choice only',
        'specRef': 'KHR_node_camera_hint:103'
      },
    if (expressions.isNotEmpty)
      {
        'text': 'How expression results combine with other writers is left to '
            'the host',
        'specRef': 'KHR_character_expression:264'
      },
    {'text': kFileOnlyNote, 'tool': 'validator', 'kind': 'file-only'},
  ];
  final sections = <String, List<Object>>{
    'expressions': expressions,
    'expressionMappings': mappings,
    'skeletonMappings': skeletons,
    'referencePoses': refPoses,
    'cameraHints': cams,
    'lookAtMarkers': looks,
    'nodeVisibilityHints': nvh,
    'primitiveVisibilityHints': pvh,
  };
  hostDefinedNotes.forEach((section, ref) {
    if (sections[section].isNotEmpty) {
      notes.add(<String, Object>{
        'text': 'Host-defined: ${_hostDefinedTopics[section]}',
        'topic': _hostDefinedTopics[section],
        'specRef': ref.ref,
        'tool': 'validator',
        'kind': 'host-defined',
      });
    }
  });

  return <String, Object>{
    'schema': kCharacterSemanticsSchema,
    'specRevision': kCharacterSpecRevision,
    'tool': 'validator',
    if (toolVersion != null) 'toolVersion': toolVersion,
    'file': {'name': fileName, 'sha256': null},
    'designation': designation,
    'extensions': {'layer': 'file', 'used': used, 'required': required},
    'animations': {
      'layer': 'file',
      'total': anims.length,
      'expression': exprAnims.toList()..sort(),
      'referencePose': rpSet.toList()..sort(),
      'other': other,
      'otherNames': [for (final i in other) _map(anims[i])['name']],
    },
    'expressions': {
      'layer': 'file',
      'count': expressions.length,
      'items': expressions
    },
    for (final section in sections.keys.skip(1))
      section: {'layer': 'file', 'items': sections[section]},
    'derived': const <Object>[],
    'policy': const <Object>[],
    'notes': notes,
    'issues': [
      for (final issue in issues)
        if (_isFamilyIssue(issue)) _issue(issue)
    ],
  };
}

Map<String, Object> _role(String role, Object node, List<Object> nodes) {
  final resolved = _inRange(node, nodes.length);
  return <String, Object>{
    'role': role,
    'node': node,
    'nodeName': resolved ? _map(nodes[node as int])['name'] : null,
    if (!resolved) 'unresolved': ['node'],
  };
}

List<Map<String, Object>> _items(Map<String, Object> s, String key) =>
    _list(_map(s[key])['items']).map(_map).toList();

String _plural(int n, String one, [String many]) =>
    '$n ${n == 1 ? one : many ?? '${one}s'}';

/// A file value for a terminal: strings quoted like validator messages,
/// anything else as JSON, with control and bidirectional-formatting
/// characters escaped either way.
String _q(Object value) =>
    value is String ? "'${_escape(value)}'" : _escape(jsonEncode(value));

String _escape(String value) {
  final sb = StringBuffer();
  for (final rune in value.runes) {
    if (rune == 0x0A) {
      sb.write(r'\n');
    } else if (rune == 0x09) {
      sb.write(r'\t');
    } else if (rune == 0x0D) {
      sb.write(r'\r');
    } else if (rune < 0x20 ||
        (rune >= 0x7F && rune < 0xA0) ||
        (rune >= 0x2028 && rune <= 0x202E) ||
        (rune >= 0x2066 && rune <= 0x2069)) {
      sb.write('\\u${rune.toRadixString(16).padLeft(4, '0')}');
    } else {
      sb.writeCharCode(rune);
    }
  }
  return sb.toString();
}

String _listOrNone(Iterable<String> items) =>
    items.isEmpty ? 'none' : items.join(', ');

String _suffix(Object value, String Function(Object) format) =>
    value == null ? '' : format(value);

/// A short plain-language block for stderr.
String characterSemanticsText(Map<String, Object> s) {
  final sb = StringBuffer()
    ..writeln('KHR_character semantics (file-only: this validator runs no '
        'host; nothing here is runtime behaviour)');
  void line(String text) => sb.writeln('  $text');

  final d = _map(s['designation']);
  final listed = d['listed'] == true
      ? 'listed in extensionsUsed (listing-only)'
      : 'not listed in extensionsUsed';
  final required = d['required'] == true ? 'also required' : 'not required';
  final legacy = d['legacyObject'] == true
      ? 'legacy object present (spec error)'
      : 'no legacy object';
  line('KHR_character: $listed; $required; $legacy.');

  final a = _map(s['animations']);
  final nExpr = _list(a['expression']).length;
  final nPose = _list(a['referencePose']).length;
  final nOther = _list(a['other']).length;
  line('Animations: ${a['total']} = $nExpr expression + $nPose reference '
      'pose + $nOther other.');

  final exprs = _items(s, 'expressions');
  if (exprs.isEmpty) {
    line('Expressions: none.');
  } else {
    final kinds = <String, int>{};
    for (final e in exprs) {
      final joined = _list(e['kinds']).join('+');
      final key = joined.isEmpty ? 'unclassified' : joined;
      kinds[key] = (kinds[key] ?? 0) + 1;
    }
    final withSup = exprs.where((e) => _list(e['suppressions']).isNotEmpty);
    final nSup =
        withSup.fold<int>(0, (n, e) => n + _list(e['suppressions']).length);
    final kindList = kinds.entries.map((k) => '${k.key} ${k.value}');
    line('Expressions: ${exprs.length} (${kindList.join(', ')}); '
        '${_plural(nSup, 'suppression')} on '
        '${_plural(withSup.length, 'entry', 'entries')}.');
  }

  final maps = _items(s, 'expressionMappings').map((m) =>
      '${_q(m['set'])} (${_plural(_list(m['inputs']).length, 'input')})');
  line('Expression mapping: ${_listOrNone(maps)}.');
  final skels = _items(s, 'skeletonMappings').map(
      (m) => '${_q(m['set'])} (${_plural(_list(m['roles']).length, 'role')})');
  line('Skeleton mapping: ${_listOrNone(skels)}.');
  final poses = _items(s, 'referencePoses')
      .map((p) => '#${p['animation']} ${_q(p['poseType'])}');
  line('Reference poses: ${_listOrNone(poses)}.');

  final cams = _items(s, 'cameraHints').map((c) {
    final role = c['role'] == 'default_view'
        ? "'default_view' (SHOULD; automatic choice only)"
        : _q(c['role']);
    final target = _suffix(c['targetNode'], (t) => ' -> node ${_q(t)}');
    return 'node ${c['node']} $role$target';
  });
  line('Camera hints: ${_listOrNone(cams)}.');
  final looks = _items(s, 'lookAtMarkers').map(
      (l) => 'node ${l['node']}${_suffix(l['hint'], (h) => ' (${_q(h)})')}');
  line('Look-at markers: ${_listOrNone(looks)}.');

  String roles(Map<String, Object> h) => _list(h['roles']).map(_q).join(', ');
  final vis = [
    for (final h in _items(s, 'nodeVisibilityHints'))
      'node ${h['node']} ${_q(h['displayName'])} [${roles(h)}]',
    for (final h in _items(s, 'primitiveVisibilityHints'))
      'mesh ${h['mesh']} primitive ${h['primitive']} '
          '${_q(h['displayName'])} [${roles(h)}]',
  ];
  line('Visibility hints: ${_listOrNone(vis)}.');

  final host = _list(s['notes'])
      .map(_map)
      .where((n) => n['kind'] == 'host-defined')
      .map((n) => '${n['topic']} (${n['specRef']})');
  if (host.isNotEmpty) {
    line('Host-defined (not validated): ${host.join('; ')}.');
  }
  final counts = <String, int>{};
  final refs = <String, Object>{};
  for (final i in _list(s['issues']).map(_map)) {
    final code = '${i['code']}';
    counts[code] = (counts[code] ?? 0) + 1;
    refs[code] ??= i['specRef'];
  }
  const maxIssues = 20;
  final issues = counts.keys.take(maxIssues).map((code) {
    final times = counts[code] > 1 ? ' ×${counts[code]}' : '';
    return '$code$times${_suffix(refs[code], (r) => ' ($r)')}';
  }).toList();
  if (counts.length > maxIssues) {
    issues.add('+${counts.length - maxIssues} more');
  }
  if (issues.isNotEmpty) {
    line('Family issues: ${issues.join(', ')}.');
  }
  return sb.toString();
}
