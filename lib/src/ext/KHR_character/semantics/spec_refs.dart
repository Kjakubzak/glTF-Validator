// Copyright 2026 The Khronos Group Inc.
//
// SPDX-License-Identifier: Apache-2.0

/// Spec references (`specRef`) for KHR_character-family issue codes, pinned
/// to one revision of the specification. Each quote is a verbatim excerpt of
/// the cited line. `test/semantics/spec_ref_test.dart` checks every quote
/// against the vendored lines in `test/semantics/data/`, and those lines
/// against the spec when `KHR_SPEC_DIR` is set.
library gltf.khr_character.semantics.spec_refs;

import 'package:gltf/src/errors.dart';

const String kCharacterSpecRevision = 'd854c22f';
const String kCharacterSpecCommit = 'd854c22fd66fab9140190823277fe36c91b4573f';
const String kCharacterSpecBaseUrl = 'https://github.com/Kjakubzak/glTF/blob/'
    '$kCharacterSpecCommit/extensions/2.0/Khronos/';

const List<String> khrFamilyExtensions = [
  'KHR_character',
  'KHR_character_expression',
  'KHR_character_expression_joint',
  'KHR_character_expression_mapping',
  'KHR_character_expression_morphtarget',
  'KHR_character_expression_suppression',
  'KHR_character_expression_texture_transform',
  'KHR_character_reference_pose',
  'KHR_character_skeleton_mapping',
  'KHR_mesh_primitive_visibility_hint',
  'KHR_node_camera_hint',
  'KHR_node_lookat_target',
  'KHR_node_visibility_hint',
];

const List<String> khrFamilyNotRequiredExtensions = [
  'KHR_node_camera_hint',
  'KHR_node_visibility_hint',
  'KHR_mesh_primitive_visibility_hint',
];

class SpecRef {
  final String extension;
  final int line;

  /// Verbatim text of the cited line, shown next to the link.
  final String quote;

  const SpecRef(this.extension, this.line, this.quote);

  String get ref => '$extension:$line';
}

/// A more specific line for some issues of [code]: those whose pointer
/// contains [pointerContains] and ends with [pointerEndsWith], and whose
/// arguments include [argument], when given.
class SpecRefOverride {
  final String code;
  final SpecRef ref;
  final String pointerContains;
  final String pointerEndsWith;
  final String argument;

  const SpecRefOverride(this.code, this.ref,
      {this.pointerContains, this.pointerEndsWith, this.argument});

  bool matches(Issue issue) {
    final pointer = issue.pointer ?? '';
    return issue.type.code == code &&
        (pointerContains == null || pointer.contains(pointerContains)) &&
        (pointerEndsWith == null || pointer.endsWith(pointerEndsWith)) &&
        (argument == null || issue.args.contains(argument));
  }
}

/// Argument that marks a non-concrete target caused by a `matrix` node.
const String kMatrixNodeArgument = 'matrix';

const _ch = 'KHR_character';
const _ex = 'KHR_character_expression';
const _rp = 'KHR_character_reference_pose';
const _cam = 'KHR_node_camera_hint';

const Map<String, SpecRef> khrFamilySpecRefs = {
  'KHR_CHARACTER_LEGACY_OBJECT':
      SpecRef(_ch, 39, '`KHR_character` property **MUST NOT** appear'),
  'KHR_CHARACTER_EXPRESSION_DUPLICATE_NAME':
      SpecRef(_ex, 117, '`name` **MUST** be unique among all entries'),
  'KHR_CHARACTER_EXPRESSION_NON_CONCRETE_TARGET': SpecRef(
      _ex, 159, '**MUST** resolve to a concrete mutable Asset Object Model'),
  'KHR_CHARACTER_EXPRESSION_SAMPLER_TOO_FEW_KEYS': SpecRef(_ex, 143,
      'Every sampler in `S` **MUST** contain at least two input keys.'),
  'KHR_CHARACTER_EXPRESSION_VALIDATION_INCOMPLETE':
      SpecRef(_ex, 205, '**MUST NOT** report the affected checks as complete.'),
  'KHR_CHARACTER_EXPRESSION_CLASSIFIER_OVERLAP': SpecRef(_ex, 256,
      '**MUST NOT** occur in more than one derived expression extension'),
  'KHR_CHARACTER_INVALID_EXPRESSION_TARGET': SpecRef(
      'KHR_character_expression_morphtarget',
      75,
      'Each listed channel **MUST** target morph weights'),
  'KHR_CHARACTER_INVALID_TEXTURE_EXPRESSION_POINTER': SpecRef(
      'KHR_character_expression_texture_transform',
      79,
      'pointer resolves to the `offset`, `scale`, or `rotation` property'),
  'KHR_CHARACTER_SUPPRESSION_IGNORED_THRESHOLD': SpecRef(
      'KHR_character_expression_suppression',
      94,
      'an exporter **MUST NOT** write `threshold`'),
  'KHR_CHARACTER_REFERENCE_POSE_NO_CHANNELS':
      SpecRef(_rp, 103, 'The animation **MUST** contain at least one channel.'),
  'KHR_CHARACTER_REFERENCE_POSE_INVALID_TARGET':
      SpecRef(_rp, 104, 'Every channel **MUST** target an ordinary node'),
  'KHR_CHARACTER_REFERENCE_POSE_INPUT_COUNT':
      SpecRef(_rp, 105, '**MUST** have `count` equal to `1`.'),
  'KHR_CHARACTER_REFERENCE_POSE_INVALID_INTERPOLATION':
      SpecRef(_rp, 106, '**MUST** be `LINEAR` or `STEP`'),
  'KHR_NODE_CAMERA_HINT_SELF_REFERENCE': SpecRef(
      _cam, 68, '**MUST NOT** refer to the node containing the camera hint'),
};

/// Codes with several causes resolve by the issue pointer or arguments; the
/// first matching override wins.
const List<SpecRefOverride> khrFamilySpecRefOverrides = [
  SpecRefOverride(
      'KHR_CHARACTER_INVALID_EXPRESSION_TARGET',
      SpecRef('KHR_character_expression_joint', 75,
          'Each listed channel **MUST** target node `translation`'),
      pointerContains: '/KHR_character_expression_joint/'),
  SpecRefOverride('KHR_CHARACTER_EXPRESSION_VALIDATION_INCOMPLETE',
      SpecRef(_ex, 207, 'cannot completely validate the affected target'),
      pointerEndsWith: '/target'),
  SpecRefOverride('KHR_CHARACTER_EXPRESSION_VALIDATION_INCOMPLETE',
      SpecRef(_ex, 256, 'validation of this rule for that entry is incomplete'),
      pointerEndsWith: '/extensions'),
  SpecRefOverride(
      'KHR_CHARACTER_EXPRESSION_NON_CONCRETE_TARGET',
      SpecRef(
          _ex, 161, 'core glTF forbids `matrix` on a node referenced by an'),
      argument: kMatrixNodeArgument),
];

const Map<String, SpecRef> prohibitedRequiredSpecRefs = {
  'KHR_node_camera_hint': SpecRef(_cam, 31,
      '**MUST NOT** list `KHR_node_camera_hint` in `extensionsRequired`'),
  'KHR_node_visibility_hint': SpecRef('KHR_node_visibility_hint', 34,
      '**MUST NOT** list it in `extensionsRequired`'),
  'KHR_mesh_primitive_visibility_hint': SpecRef(
      'KHR_mesh_primitive_visibility_hint',
      32,
      '**MUST NOT** list it in `extensionsRequired`'),
};

/// Returns the full [SpecRef] for [issue], or `null` for issues outside the
/// KHR_character family.
SpecRef characterSpecRefEntryFor(Issue issue) {
  final code = issue.type.code;
  if (code == SemanticError.prohibitedExtensionRequired.code) {
    return issue.args.isEmpty
        ? null
        : prohibitedRequiredSpecRefs[issue.args.first.toString()];
  }
  for (final override in khrFamilySpecRefOverrides) {
    if (override.matches(issue)) {
      return override.ref;
    }
  }
  return khrFamilySpecRefs[code];
}

/// Returns `<ExtensionName>:<line>` for [issue], or `null` for issues outside
/// the KHR_character family.
String characterSpecRefFor(Issue issue) => characterSpecRefEntryFor(issue)?.ref;

/// Returns the pinned URL of a `<ExtensionName>:<line>` reference.
String characterSpecRefUrl(String ref) {
  final colon = ref.lastIndexOf(':');
  return '$kCharacterSpecBaseUrl${ref.substring(0, colon)}/README.md'
      '#L${ref.substring(colon + 1)}';
}
