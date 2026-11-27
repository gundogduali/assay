/// The baseline commands judge with both engines: assay's own engine for
/// real, and a standard analysis command that is recorded, so that no
/// program is started. What the command reports, an SDK lint or a warning
/// of the analyzer's own, is recorded and removed like a violation of a rule
/// of assay.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/baseline_project.dart';
import '../support/console_text.dart';
import '../support/standard_analysis.dart';
import '../support/violations.dart';

/// A file whose future nobody awaits, on its line 4.
const _unawaited =
    'Future<void> save() async {}\n'
    '\n'
    'Future<void> run() async {\n'
    '  save();\n'
    '}\n';

/// A file with double quotes, on its line 1.
const _doubleQuotes = 'const greeting = "hello";\n';

/// The entry of the blocking SDK lint that [_reporting] reports.
final BaselineEntry _ofBlockingLint = entryFor(
  'unawaited_futures',
  '  save();\n',
  file: 'lib/saving.dart',
);

/// The entry of the advisory SDK lint that [_reporting] reports.
final BaselineEntry _ofAdvisoryLint = entryFor(
  'prefer_single_quotes',
  _doubleQuotes,
  file: 'lib/greeting.dart',
);

/// A baseline project with the two files the SDK lints are reported in.
Future<String> _project() => baselineProject({
  'lib/saving.dart': _unawaited,
  'lib/greeting.dart': _doubleQuotes,
});

/// A standard analysis command that reports, in [project], a blocking SDK
/// lint in `lib/saving.dart` when [blocking], an advisory one in
/// `lib/greeting.dart` when [advisory], and a compile error in the file
/// [notCompiling] when one is given.
RecordedRuns _reporting(
  String project, {
  bool blocking = true,
  bool advisory = true,
  String? notCompiling,
}) => RecordedRuns(
  stdout: reportOf([
    if (blocking)
      diagnostic(
        code: 'unawaited_futures',
        file: p.join(project, 'lib', 'saving.dart'),
        severity: 'WARNING',
        at: rangeAt(4, 3, 7),
      ),
    if (advisory)
      diagnostic(
        code: 'prefer_single_quotes',
        file: p.join(project, 'lib', 'greeting.dart'),
        at: rangeAt(1, 18, 25),
      ),
    if (notCompiling != null)
      diagnostic(
        code: 'undefined_identifier',
        file: p.joinAll([project, ...p.posix.split(notCompiling)]),
        severity: 'ERROR',
      ),
  ]),
);

void main() {
  group('baseline update --add judges with both engines:', () {
    test('it records what the standard analysis command reports, a '
        'blocking SDK lint and an advisory one, beside the violations of '
        "assay's rules, under one growth record", () async {
      final project = await _project();

      final run = await runIn(project, [
        'baseline',
        'update',
        '--add',
      ], analysis: _reporting(project));

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(
        baselineFileOf(project).readAsStringSync(),
        Baseline(
          growth: [BaselineGrowthRecord(seq: 1, at: theFirstDay, added: 5)],
          entries: [
            ...entriesOfTheFirstDay(),
            _ofBlockingLint,
            _ofAdvisoryLint,
          ],
        ).toText(),
      );
      expect(titlesIn(run.out).last, 'ok Baseline created');
      expect(rowsOfBox(run.out, 'ok Baseline created'), [
        '5 entries * growth record 1',
        '-> Next: commit `assay_baseline.json`.',
      ]);
    });

    test('the standard analysis command is run once, on the whole '
        'project', () async {
      final project = await _project();
      final analysis = _reporting(project);

      await runIn(project, ['baseline', 'update', '--add'], analysis: analysis);

      expect(analysis.calls, hasLength(1));
      expect(analysis.calls.single.directory, project);
      expect(analysis.calls.single.arguments, ['analyze', '--format=json']);
    });

    test('a file in which only the standard analysis command finds a '
        'compile error is not judged: no violation in it is recorded, and '
        'the line says so', () async {
      final project = await _project();

      final run = await runIn(project, [
        'baseline',
        'update',
        '--add',
      ], analysis: _reporting(project, notCompiling: 'lib/old.dart'));

      expect(run.exitCode, 0);
      expect(baselineOf(project).entries, [_ofAdvisoryLint, _ofBlockingLint]);
      expect(titlesIn(run.out).last, 'ok Baseline created');
      expect(rowsOfBox(run.out, 'ok Baseline created'), [
        '2 entries * growth record 1 * 1 file not judged',
        '-> Next: commit `assay_baseline.json`.',
      ]);
    });

    test('it exits with 3 and writes no baseline when the standard '
        'analysis command could not be run', () async {
      final project = await _project();

      final run = await runIn(project, [
        'baseline',
        'update',
        '--add',
      ], analysis: RecordedRuns(exitCode: 64, stderr: 'No pubspec.\n'));

      expect(run.exitCode, 3);
      expect(run.err, startsWith('assay could not run: '));
      expect(run.out, isEmpty);
      expect(baselineFileOf(project).existsSync(), isFalse);
    });
  });

  group('in a project whose baseline holds the violations of both '
      'engines,', () {
    late String project;

    setUp(() async {
      project = await _project();
      await runIn(project, [
        'baseline',
        'update',
        '--add',
      ], analysis: _reporting(project));
    });

    test('baseline update removes the entry of an SDK lint that the '
        'standard analysis command reports no longer, and keeps the one it '
        'still reports', () async {
      final run = await runIn(project, [
        'baseline',
        'update',
      ], analysis: _reporting(project, blocking: false));

      expect(run.exitCode, 0);
      expect(baselineOf(project).entries, [
        _ofAdvisoryLint,
        ...entriesOfTheFirstDay(),
      ]);
      expect(titlesIn(run.out).last, 'ok Baseline updated');
      expect(rowsOfBox(run.out, 'ok Baseline updated'), [
        '4 entries * 1 removed',
        '-> Next: commit `assay_baseline.json`.',
      ]);
    });

    test('baseline update leaves alone the entries of a file that only '
        'the standard analysis command finds a compile error in', () async {
      final before = baselineFileOf(project).readAsStringSync();

      final run = await runIn(
        project,
        ['baseline', 'update'],
        analysis: _reporting(
          project,
          blocking: false,
          notCompiling: 'lib/saving.dart',
        ),
      );

      expect(run.exitCode, 0);
      expect(baselineFileOf(project).readAsStringSync(), before);
      expect(titlesIn(run.out).last, 'ok Baseline unchanged');
      expect(rowsOfBox(run.out, 'ok Baseline unchanged'), [
        '5 entries * 1 file not judged',
      ]);
    });

    test('baseline status counts the entry of an SDK lint that no longer '
        'matches, counts none as not judged, and changes nothing', () async {
      final before = baselineFileOf(project).readAsStringSync();

      final run = await runIn(project, [
        'baseline',
        'status',
      ], analysis: _reporting(project, advisory: false));

      expect(run.exitCode, 0);
      expect(titlesIn(run.out).last, '! Baseline');
      expect(rowsOfBox(run.out, '! Baseline'), [
        '5 entries * 1 no longer matches',
        '-> Next: run `assay baseline update` to remove it.',
      ]);
      expect(baselineFileOf(project).readAsStringSync(), before);
    });

    test("check, which judges with assay's engine only, does not remove "
        'the entry of an SDK lint', () async {
      final before = baselineFileOf(project).readAsStringSync();

      final run = await runIn(project, ['check']);

      expect(run.exitCode, 0);
      expect(
        rowsOfBox(run.out, 'ok PASS').first,
        '0 blocking * 0 advisory * 0 of 4 files * 3 in the baseline',
      );
      expect(before, contains('"rule": "unawaited_futures"'));
      expect(baselineFileOf(project).readAsStringSync(), before);
    });
  });
}
