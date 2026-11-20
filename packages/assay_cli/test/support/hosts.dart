/// Both hosts, run on one fixture project: assay's engine through the
/// `check` command, and the analyzer host through the real standard analysis
/// command with assay's plugin loaded by the analysis server.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'fixtures.dart';

/// What `check` gave in the fixture project named [fixture]: its exit code,
/// its result as the JSON reporter writes it, and the place of every
/// violation as `<rule> <file>:<line>:<column>`.
Future<({int exitCode, Map<String, Object?> result, List<String> violations})>
checkFixture(String fixture) async {
  final out = StringBuffer();
  final exitCode = await runAssay(
    ['check', '--reporter', 'json'],
    workingDirectory: fixtureProject(fixture),
    out: out,
    err: StringBuffer(),
  );
  final result = jsonDecode('$out') as Map<String, Object?>;
  return (
    exitCode: exitCode,
    result: result,
    violations: [
      for (final violation in result['violations']! as List<Object?>)
        if (violation case {
          'rule': final String rule,
          'file': final String file,
          'range': {
            'startLine': final int line,
            'startColumn': final int column,
          },
        })
          '$rule $file:$line:$column',
    ],
  );
}

/// What the standard analysis command gave in the fixture project named
/// [fixture]: its exit code, and every diagnostic it reported as
/// `<SEVERITY> <code> <file>:<line>:<column>`, in the order of the files and
/// of the places in each.
///
/// This is slow: the analysis server compiles the plugin on first use.
Future<({int exitCode, List<String> diagnostics})> analyzeFixture(
  String fixture,
) async {
  final project = fixtureProject(fixture);

  // Every package a fixture needs is one the workspace itself resolved.
  final resolution = await _dart(['pub', 'get', '--offline'], project);
  if (resolution.exitCode != 0) {
    fail('The fixture $fixture did not resolve:\n${resolution.stderr}');
  }

  final analysis = await _dart(['analyze', '--format=json'], project);
  final report = LineSplitter.split(
    '${analysis.stdout}',
  ).firstWhere((line) => line.startsWith('{'), orElse: () => '');
  if (report.isEmpty) {
    fail(
      'The standard analysis command gave no report for $fixture:\n'
      '${analysis.stdout}\n${analysis.stderr}',
    );
  }
  final found = <({String file, int line, int column, String text})>[
    if (jsonDecode(report) case {'diagnostics': final List<Object?> entries})
      for (final entry in entries)
        if (entry case {
          'code': final String code,
          'severity': final String severity,
          'location': {
            'file': final String path,
            'range': {
              'start': {'line': final int line, 'column': final int column},
            },
          },
        })
          (
            file: p.posix.joinAll(p.split(p.relative(path, from: project))),
            line: line,
            column: column,
            text: '$severity $code',
          )
        else
          throw FormatException('Not a diagnostic of the JSON report', entry),
  ];
  found.sort((a, b) {
    final byFile = a.file.compareTo(b.file);
    if (byFile != 0) return byFile;
    final byLine = a.line.compareTo(b.line);
    return byLine != 0 ? byLine : a.column.compareTo(b.column);
  });
  return (
    exitCode: analysis.exitCode,
    diagnostics: [
      for (final one in found)
        '${one.text} ${one.file}:${one.line}:${one.column}',
    ],
  );
}

Future<ProcessResult> _dart(List<String> arguments, String directory) =>
    Process.run(
      Platform.resolvedExecutable,
      arguments,
      workingDirectory: directory,
    );
