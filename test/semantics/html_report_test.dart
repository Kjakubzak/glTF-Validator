// Copyright 2026 The Khronos Group Inc.
//
// SPDX-License-Identifier: Apache-2.0

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:gltf/cmd_line.dart' as cmd_line;
import 'package:gltf/gltf.dart';
import 'package:gltf/khr_character_semantics.dart';
import 'package:gltf/src/errors.dart';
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

  group('page logic (static checks)', () {
    test('never parses markup from strings', () {
      for (final api in [
        'innerHTML',
        'outerHTML',
        'insertAdjacentHTML',
        'document.write',
        'DOMParser',
        'eval(',
        'new Function'
      ]) {
        expect(kSemanticReportTemplate, isNot(contains(api)), reason: api);
      }
    });

    test('print styles let long sections flow and keep headings with content',
        () {
      final print = RegExp(r'@media print \{(.*?)\n\}', dotAll: true)
          .firstMatch(kSemanticReportTemplate)
          .group(1);
      expect(print, isNot(contains('avoid-page')));
      expect(print, contains('break-after: avoid'));
      expect(print, contains('table.matrix'));
      expect(print, contains('@page'));
    });

    test('long file strings wrap and the template documents its data', () {
      const t = kSemanticReportTemplate;
      expect(t, contains('#summary .sub { overflow-wrap: anywhere; }'));
      expect(t, contains('h3 .mono { overflow-wrap: anywhere; }'));
      expect(t, contains('section li { overflow-wrap: anywhere; }'));
      final print = RegExp(r'@media print \{(.*?)\n\}', dotAll: true)
          .firstMatch(t)
          .group(1);
      expect(print, contains('td { overflow-wrap: break-word; }'));
      expect(print, contains('td.longword { overflow-wrap: anywhere; }'));
      expect(print, isNot(contains('td { overflow-wrap: anywhere; }')));
      expect(print, contains('table { max-width: 100%;'));
      expect(print, contains('.tablewrap { break-before: avoid;'));
      expect(t, contains('familyExtensions'));
      expect(
          t.substring(0, t.indexOf('</head>')), contains('familyExtensions'));
    });

    test('pointers break after slashes, not mid-token', () {
      const t = kSemanticReportTemplate;
      final ptr = RegExp(r'\n\.ptr \{([^}]*)\}').firstMatch(t).group(1);
      expect(ptr, contains('overflow-wrap: break-word;'));
      expect(ptr, contains('word-break: normal;'));
      expect(ptr, isNot(contains('anywhere')));
      expect(
          t,
          contains('h("span", { "class": "ptr" }, '
              'breakAfter(KHR_LOGIC.pointerParts(i.pointer)'));
      expect(t, contains('[part, h("wbr")]'));
    });

    test('a pointer segment too long for the cell may break anywhere', () {
      const t = kSemanticReportTemplate;
      expect(t, contains('\n.ptr .longseg { overflow-wrap: anywhere; }'));
      expect(
          t,
          contains('breakAfter(KHR_LOGIC.pointerParts(i.pointer)'
              '.map(longSegment))'));
      expect(
          t,
          contains('return KHR_LOGIC.longRun(part) '
              '? h("span", { "class": "longseg" }, part) : part;'));
    });

    test('vendored tokens drive the theme variables', () {
      final root = RegExp(r'\n:root \{(.*?)\n\}', dotAll: true)
          .firstMatch(kSemanticReportTemplate)
          .group(1);
      for (final name in ['bg', 'surface', 'file', 'violation', 'host']) {
        expect(root, contains('--$name: var(--tk-$name,'), reason: name);
      }
    });

    test('words suppressions by type', () {
      expect(kSemanticReportTemplate, contains('(default 0)'));
      expect(kSemanticReportTemplate,
          contains('contributes 0 unless a supported companion defines it'));
      expect(kSemanticReportTemplate, contains('threshold ignored'));
    });

    test('reds only errors whose default severity is Error', () {
      expect(kSemanticReportTemplate, contains('defaultSeverity'));
      expect(kSemanticReportTemplate, contains('raised by configuration'));
    });

    test('cites the right README for each hint rule', () {
      for (final ref in [
        'KHR_node_camera_hint:31',
        'KHR_node_visibility_hint:34',
        'KHR_mesh_primitive_visibility_hint:32',
        'KHR_mesh_primitive_visibility_hint:45',
      ]) {
        expect(kSemanticReportTemplate, contains('"$ref"'), reason: ref);
      }
      expect(kSemanticReportTemplate, contains('label > roles'));
    });
  });

  group('severity overrides', () {
    Future<Map<String, Object>> overridden({bool semantics}) async {
      const path = 'test/semantics/data/SC-Body.glb';
      final context = Context(
          options: ValidationOptions(
              severityOverrides: {'NODE_EMPTY': Severity.Error}));
      final reader = GltfReader.filename(File(path).openRead(), path, context);
      final result = await reader.read();
      return ValidationResult(Uri.parse(path), reader.context, result,
              writeTimestamp: false, semantics: semantics)
          .toMap();
    }

    List<Map<String, Object>> messages(Map<String, Object> report) =>
        ((report['issues'] as Map)['messages'] as List)
            .cast<Map<String, Object>>();

    test('semantics mode records the default severity of overridden issues',
        () async {
      final m = messages(await overridden(semantics: true))
          .firstWhere((m) => m['code'] == 'NODE_EMPTY');
      expect(m['severity'], Severity.Error.index);
      expect(m['defaultSeverity'], Severity.Information.index);
      expect(
          messages(await overridden(semantics: true))
              .where((m) => m['code'] != 'NODE_EMPTY')
              .where((m) => m.containsKey('defaultSeverity')),
          isEmpty);
    });

    test('default mode is unchanged', () async {
      expect(
          messages(await overridden(semantics: false))
              .where((m) => m.containsKey('defaultSeverity')),
          isEmpty);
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

    test('writes the token variables from the tokens it is given', () async {
      final report = await _report('test/semantics/data/proxy.glb');
      final tokens = jsonDecode(kDebugTokensJson) as Map<String, Object>;
      (tokens['panel'] as Map)['background'] = '#123456';
      ((tokens['classes'] as Map)['violation'] as Map)['fill'] = '#ABCDEF';
      final html =
          renderSemanticReportHtml(report, tokensJson: jsonEncode(tokens));
      final vars = RegExp('<style id="khr-token-vars">(.*?)</style>')
          .firstMatch(html)
          .group(1);
      expect(vars, contains('--tk-bg:#123456;'));
      expect(vars, contains('--tk-violation:#ABCDEF;'));
      final standard = RegExp('<style id="khr-token-vars">(.*?)</style>')
          .firstMatch(renderSemanticReportHtml(report))
          .group(1);
      expect(standard, contains('--tk-bg:#15171C;'));
    });

    test('marks load failures as tool issues, not spec errors', () async {
      final dir = Directory.systemTemp.createTempSync('khr_missing_');
      try {
        final map = (jsonDecode(
                File('test/ext/KHR_character/data/valid_complete.gltf')
                    .readAsStringSync()) as Map)
            .cast<String, Object>();
        ((map['buffers'] as List)[0] as Map)['uri'] = 'missing.bin';
        final file = File('${dir.path}/missing.gltf')
          ..writeAsStringSync(jsonEncode(map));
        final out = StringBuffer();
        cmd_line.outPipe = out;
        cmd_line.errPipe = StringBuffer();
        await cmd_line.run(['-o', '-s', file.path]);
        exitCode = 0;
        final report = jsonDecode(out.toString()) as Map<String, Object>;
        final codes = ((report['issues'] as Map)['messages'] as List)
            .map<Object>((Object m) => (m as Map)['code']);
        expect(codes, contains('IO_ERROR'));
        final data = _embedded(renderSemanticReportHtml(report));
        expect(data['toolIssueCodes'], contains('IO_ERROR'));
      } finally {
        cmd_line.outPipe = stdout;
        cmd_line.errPipe = stderr;
        dir.deleteSync(recursive: true);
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
