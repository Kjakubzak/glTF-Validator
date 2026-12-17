// Copyright 2026 The Khronos Group Inc.
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('every element the web tool queries exists in its page', () {
    final script = File('web/scripts/validator.dart').readAsStringSync();
    final page = File('web/index.html').readAsStringSync();
    final ids = RegExp(r"querySelector\('#([A-Za-z]+)'\)")
        .allMatches(script)
        .map((m) => m.group(1))
        .toList();
    expect(ids, containsAll(<String>['semantics', 'semanticReport']));
    for (final id in ids) {
      expect(page, contains('id="$id"'), reason: id);
    }
  });

  test('the semantic report link is a button on its own line', () {
    final page = File('web/index.html').readAsStringSync();
    final styles = File('web/styles/styles.css').readAsStringSync();
    expect(page, contains('<p id="semanticsOption">'));
    expect(styles, contains('#semanticReport {'));
  });
}
