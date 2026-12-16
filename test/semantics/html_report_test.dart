// Copyright 2026 The Khronos Group Inc.
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:gltf/cmd_line.dart' as cmd_line;
import 'package:gltf/gltf.dart';
import 'package:gltf/khr_character_semantics.dart';
import 'package:gltf/src/ext/KHR_character/semantics/semantic_report_assets.g.dart';
import 'package:test/test.dart';

const _dir = 'lib/src/ext/KHR_character/semantics';

Future<Map<String, Object>> _report(String path) async {
  final reader = GltfReader.filename(File(path).openRead(), path);
  final result = await reader.read();
  return ValidationResult(Uri.parse(path), reader.context, result,
          writeTimestamp: false, semantics: true)
      .toMap();
}

Future<Map<String, Object>> _reportOfMap(Map<String, Object> map) async {
  final reader =
      GltfJsonReader(Stream<List<int>>.value(utf8.encode(jsonEncode(map))));
  final result = await reader.read();
  return ValidationResult(Uri.parse('crafted.gltf'), reader.context, result,
          writeTimestamp: false, semantics: true)
      .toMap();
}

/// A namespace name, never fetched.
const _svgNamespace = 'http://www.w3.org/2000/svg';

final _url = RegExp(r'''https?://[^\s"'<>)\\]+''');

/// Ids of the sections the report must render, in page order.
const _sections = [
  'summary',
  'designation',
  'animations',
  'expressions',
  'suppression',
  'mapping',
  'skeleton',
  'poses',
  'hints',
  'issues',
  'notes',
];

Map<String, Object> _embedded(String html) {
  final match = RegExp(
          '<script type="application/json" id="khr-semantic-report">'
          '(.*?)</script>',
          dotAll: true)
      .firstMatch(html);
  expect(match, isNotNull);
  return (jsonDecode(match.group(1)) as Map).cast<String, Object>();
}

void main() {
  group('template assets', () {
    test('generated constants match the template and tokens files', () {
      expect(kSemanticReportTemplate,
          File('$_dir/semantic-report.html').readAsStringSync());
      expect(
          kDebugTokensJson, File('$_dir/debug-tokens.json').readAsStringSync());
    });

    test('tokens keep their version string', () {
      final tokens = jsonDecode(kDebugTokensJson) as Map<String, Object>;
      expect(tokens['version'], 'khr-debug-tokens/1');
      expect(tokens['specRevision'], kCharacterSpecRevision);
    });

    test('template is offline: no external resources, only spec links', () {
      const template = kSemanticReportTemplate;
      expect(template, isNot(contains('<link')));
      expect(template, isNot(contains('@import')));
      expect(template, isNot(matches(RegExp('<script[^>]+src='))));
      expect(template, isNot(matches(RegExp(r'url\(\s*["\x27]?https?:'))));
      for (final m in _url.allMatches(template)) {
        if (m.group(0) == _svgNamespace) {
          continue;
        }
        expect(m.group(0), startsWith(kCharacterSpecBaseUrl),
            reason: m.group(0));
      }
      expect(template, contains('khr-semantic-report/1'));
    });

    test('template has every section and the fixed wording', () {
      for (final id in _sections) {
        expect(kSemanticReportTemplate, contains('id="$id"'), reason: id);
      }
      expect(kSemanticReportTemplate,
          contains('file-only: this validator runs no host'));
      expect(kSemanticReportTemplate, contains("three.js viewer's Debug mode"));
      expect(kSemanticReportTemplate, contains('prefers-color-scheme: light'));
      expect(kSemanticReportTemplate, contains('@media print'));
    });
  });

  group('renderSemanticReportHtml', () {
    test('embeds the report with file name only and spec data', () async {
      final report = await _report('test/semantics/data/SC-FacePlus.glb');
      final html = renderSemanticReportHtml(report);
      expect(html, startsWith('<!DOCTYPE html>'));
      expect(html, isNot(contains('@@KHR_')));
      final data = _embedded(html);
      expect(data['file'], 'SC-FacePlus.glb');
      expect(data['specBaseUrl'], kCharacterSpecBaseUrl);
      expect((data['semantics'] as Map)['tool'], 'validator');
      expect(jsonEncode(data), isNot(contains('test/semantics')));
      expect((data['specQuotes'] as Map)['KHR_character:39'],
          contains('**MUST NOT**'));
      final tokens = jsonDecode(RegExp(
              '<script type="application/json" id="khr-debug-tokens">'
              '(.*?)</script>',
              dotAll: true)
          .firstMatch(html)
          .group(1)) as Map<String, Object>;
      expect(tokens['version'], 'khr-debug-tokens/1');
      for (final m in _url.allMatches(html)) {
        if (m.group(0) == _svgNamespace) {
          continue;
        }
        expect(m.group(0), startsWith(kCharacterSpecBaseUrl),
            reason: m.group(0));
      }
    });

    test('accepts a bare X-1 summary', () async {
      final report = await _report('test/semantics/data/proxy.glb');
      final html =
          renderSemanticReportHtml(report['semantics'] as Map<String, Object>);
      final data = _embedded(html);
      expect(data['file'], 'proxy.glb');
      expect(data['report'], isNull);
    });

    test('file strings cannot break out of the data block', () async {
      final html = renderSemanticReportHtml(await _reportOfMap(<String, Object>{
        'asset': {'version': '2.0'},
        'extensionsUsed': ['KHR_node_camera_hint'],
        'nodes': [
          {
            'name': '</script><script>alert(1)</script>',
            'extensions': {
              'KHR_node_camera_hint': {'role': 'portrait'}
            }
          }
        ],
        'scenes': [
          {
            'nodes': [0]
          }
        ],
      }));
      expect(html, isNot(contains('<script>alert')));
      final data = _embedded(html);
      final cams =
          ((data['semantics'] as Map)['cameraHints'] as Map)['items'] as List;
      expect((cams.first as Map)['nodeName'],
          '</script><script>alert(1)</script>');
    });
  });

  group('--html', () {
    Directory tmp;
    StringBuffer out;
    StringBuffer err;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('khr_html_');
      out = StringBuffer();
      err = StringBuffer();
      cmd_line.outPipe = out;
      cmd_line.errPipe = err;
    });
    tearDown(() {
      cmd_line.outPipe = stdout;
      cmd_line.errPipe = stderr;
      tmp.deleteSync(recursive: true);
    });

    test('writes one self-contained file and implies -s', () async {
      final target = '${tmp.path}/report.html';
      await cmd_line
          .run(['-o', '--html', target, 'test/semantics/data/SC-Body.glb']);
      expect(tmp.listSync().map((e) => e.path), [target]);
      final html = File(target).readAsStringSync();
      expect(_embedded(html)['file'], 'SC-Body.glb');
      final report = jsonDecode(out.toString()) as Map<String, Object>;
      expect(report, contains('semantics'));
      expect(err.toString(), contains('HTML report: report.html'));
    });

    test('keeps the JSON and fails cleanly when the HTML cannot be written',
        () async {
      final target = '${tmp.path}/missing/dir/report.html';
      await cmd_line
          .run(['-o', '--html', target, 'test/semantics/data/SC-Body.glb']);
      final code = exitCode;
      exitCode = 0;
      expect(jsonDecode(out.toString()), contains('semantics'));
      expect(
          err.toString(), contains('Cannot write the HTML report report.html'));
      expect(err.toString(), isNot(contains(tmp.path)));
      expect(code, isNot(0));
      expect(tmp.listSync(), isEmpty);
    });

    test('is refused for directory input', () async {
      await cmd_line.run(['--html', '${tmp.path}/x.html', 'test/semantics']);
      expect(err.toString(), contains('--html cannot be used with directory'));
      expect(tmp.listSync(), isEmpty);
      exitCode = 0;
    });
  });
}
