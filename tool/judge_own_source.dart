/// The repository check: assay's own source, judged with assay's own
/// `strict` preset, has no violation of either tier.
///
///     dart tool/judge_own_source.dart
///
/// It runs the gate on the whole project once in each package of the
/// workspace that holds Dart source, with the command-line program started
/// from the source of this workspace and never from an activated copy, and
/// exits with 0 only when every run passed and counted nothing.
///
/// How the packages are covered. A run of assay judges one analysis root:
/// the directory the command runs in, configured by the options file of
/// that directory. So there is one run for each of [_judged], and each of
/// those directories has an options file of one line, which includes the
/// options file at the root of the workspace. That file includes the
/// development variant of the `strict` preset, which loads the plugin by
/// path, and states the one exclusion: the fixture directories, whose files
/// carry violations on purpose. `packages/assay_lints` holds the preset
/// files and no Dart source, so no rule judges anything in it. The scripts
/// directly in `tool/` are in no package and no run judges them; the
/// standard analysis command, run at the root by `tool/leg.dart`, reports
/// on them under the same preset.
///
/// What fails the check besides a failing gate. The gate passes with
/// advisory violations, and it does not count a violation the baseline
/// knows. This repository keeps both at zero, so the check counts them
/// itself: an advisory violation fails it, a baseline file fails it, and so
/// does a rule that the options switch off and any preset but `strict`.
library;

import 'dart:convert';
import 'dart:io';

/// The packages whose source is judged, each in a run of its own.
const _judged = ['packages/assay', 'packages/assay_cli', 'tool/corpus_harness'];

/// The command-line program, in the source of this workspace.
const _program = 'packages/assay_cli/bin/assay.dart';

/// The file the baseline of a project is kept in.
const _baselineFile = 'assay_baseline.json';

Future<void> main() async {
  final root = File.fromUri(Platform.script).parent.parent.path;
  final scratch = Directory.systemTemp.createTempSync('assay_own_source_');
  final failures = <String>[];
  try {
    for (final package in _judged) {
      stdout.writeln('\n=== $package');
      final found = await _judge(root, package, scratch);
      stdout.writeln(found.isEmpty ? 'passed   $package' : 'FAILED   $package');
      failures.addAll([for (final one in found) '$package: $one']);
    }
  } finally {
    scratch.deleteSync(recursive: true);
  }

  stdout.writeln("\n=== assay's own source under the strict preset");
  failures.forEach(stdout.writeln);
  stdout.writeln(
    failures.isEmpty
        ? 'The repository check passed: no violation of either tier in '
              '${_judged.join(', ')}.'
        : 'The repository check FAILED.',
  );
  exitCode = failures.isEmpty ? 0 : 1;
}

/// Runs the gate on the whole project in [package] and returns what fails
/// the check there, in words; nothing when the package is clean.
Future<List<String>> _judge(
  String root,
  String package,
  Directory scratch,
) async {
  final separator = Platform.pathSeparator;
  final directory = '$root$separator${package.replaceAll('/', separator)}';
  final report = File(
    '${scratch.path}$separator${package.replaceAll('/', '_')}.json',
  );
  final process = await Process.start(
    Platform.resolvedExecutable,
    [
      '$root$separator${_program.replaceAll('/', separator)}',
      'gate',
      '--scope',
      'project',
      '--reporter',
      'console',
      '--reporter',
      'json:${report.path}',
    ],
    workingDirectory: directory,
    mode: ProcessStartMode.inheritStdio,
  );
  final code = await process.exitCode;

  return [
    if (code != 0) 'the gate failed, exit code $code',
    if (File('$directory$separator$_baselineFile').existsSync())
      'there is a baseline file, $_baselineFile',
    if (report.existsSync())
      ..._countedIn(report.readAsStringSync())
    else
      'the gate wrote no result',
  ];
}

/// What the result of a gate run, the JSON text [result], holds that fails
/// the check although the gate may have passed.
List<String> _countedIn(String result) {
  if (jsonDecode(result) case {
    'config': {
      'preset': final Object? preset,
      'rulesOff': final List<Object?> off,
    },
    'summary': {
      'blocking': final int blocking,
      'advisory': final int advisory,
      'inBaseline': final int inBaseline,
    },
  }) {
    return [
      if (preset != 'strict') 'the preset is $preset, and not strict',
      if (off.isNotEmpty) 'the options switch off ${off.join(', ')}',
      if (blocking > 0) '$blocking blocking violations',
      if (advisory > 0) '$advisory advisory violations',
      if (inBaseline > 0) '$inBaseline violations the baseline knows',
    ];
  }
  return const ['the result of the gate is not in the form the check reads'];
}
