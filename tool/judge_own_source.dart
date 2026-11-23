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
/// that directory. So there is one run for each of [packagesWithSource],
/// and each of those directories has an options file of one line, which
/// includes the options file at the root of the workspace. That file includes the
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
/// does a rule that the options switch off and any preset but `strict`. A
/// run that judged no file fails it as well: such a run passes with
/// nothing found and says nothing about the source.
///
/// The runs are side by side but for the first. The gate of each package
/// starts the standard analysis command, whose analysis server takes the
/// workspace as its root and keeps the plugin it compiles for it in one
/// directory: the first run, alone, compiles the plugin where it has
/// changed, and the others find it compiled. What each run writes is held
/// and printed once it has ended, in the order of the packages.
library;

import 'dart:convert';
import 'dart:io';

import 'own_source.dart';

/// The command-line program, in the source of this workspace.
const _program = 'packages/assay_cli/bin/assay.dart';

/// The file the baseline of a project is kept in.
const _baselineFile = 'assay_baseline.json';

Future<void> main() async {
  final root = File.fromUri(Platform.script).parent.parent.path;
  final scratch = Directory.systemTemp.createTempSync('assay_own_source_');
  final failures = <String>[];
  try {
    final [first, ...others] = packagesWithSource;
    final judged = [
      await _judge(root, first, scratch),
      ...await Future.wait([
        for (final package in others) _judge(root, package, scratch),
      ]),
    ];
    for (final (index, (:written, :found)) in judged.indexed) {
      final package = packagesWithSource[index];
      stdout
        ..writeln('\n=== $package')
        ..write(written)
        ..writeln(found.isEmpty ? 'passed   $package' : 'FAILED   $package');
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
              '${packagesWithSource.join(', ')}.'
        : 'The repository check FAILED.',
  );
  exitCode = failures.isEmpty ? 0 : 1;
}

/// Runs the gate on the whole project in [package] and returns what the run
/// wrote, and what fails the check there, in words: nothing when the
/// package is clean.
Future<({String written, List<String> found})> _judge(
  String root,
  String package,
  Directory scratch,
) async {
  final separator = Platform.pathSeparator;
  final directory = '$root$separator${package.replaceAll('/', separator)}';
  final report = File(
    '${scratch.path}$separator${package.replaceAll('/', '_')}.json',
  );
  final process = await Process.start(Platform.resolvedExecutable, [
    '$root$separator${_program.replaceAll('/', separator)}',
    'gate',
    '--scope',
    'project',
    '--reporter',
    'console',
    '--reporter',
    'json:${report.path}',
  ], workingDirectory: directory);
  final written = StringBuffer();
  await Future.wait([
    for (final stream in [process.stdout, process.stderr])
      stream.transform(utf8.decoder).forEach(written.write),
  ]);
  final code = await process.exitCode;

  final found = [
    if (code != 0) 'the gate failed, exit code $code',
    if (File('$directory$separator$_baselineFile').existsSync())
      'there is a baseline file, $_baselineFile',
    if (report.existsSync())
      ...failuresCountedIn(report.readAsStringSync())
    else
      'the gate wrote no result',
  ];
  return (written: '$written', found: found);
}
