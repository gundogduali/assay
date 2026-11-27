import 'dart:async';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/baseline_project.dart';
import '../support/console_text.dart';
import '../support/standard_analysis.dart';

final _theThirdDay = DateTime.utc(2026, 11, 22, 9, 30);

/// A line that violates the blocking rule and is in no baseline yet.
const _thirdAssertion = 'int third(int? value) => value!;\n';

void main() {
  group('baseline update --add, in a project with no baseline,', () {
    test('creates the baseline file with an entry for every violation, of '
        'both tiers, and one growth record that stamps them', () async {
      final project = await baselineProject();

      final run = await runIn(project, ['baseline', 'update', '--add']);

      expect(run.exitCode, 0);
      expect(
        baselineFileOf(project).readAsStringSync(),
        Baseline(
          growth: [BaselineGrowthRecord(seq: 1, at: theFirstDay, added: 3)],
          entries: entriesOfTheFirstDay(),
        ).toText(),
      );
      expect(
        baselineFileOf(project).readAsStringSync(),
        contains('''
  "growth": [
    {"seq": 1, "at": "2026-11-20T12:00:00Z", "added": 3}
  ],
'''),
      );
    });

    test('says that it created the baseline, how many entries it holds and '
        'under which growth record, and what to do with the file', () async {
      final project = await baselineProject();

      final run = await runIn(project, ['baseline', 'update', '--add']);

      expect(run.out, '''
+- assay baseline update --add --------------------------------------------------------------------+
| Preset  core                                                                                     |
| Rules   2                                                                                        |
| Files   2                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- ok Baseline created ----------------------------------------------------------------------------+
| 3 entries * growth record 1                                                                      |
| -> Next: commit `assay_baseline.json`.                                                           |
+--------------------------------------------------------------------------------------------------+
''');
      expect(run.err, isEmpty);
    });

    test('never records a compile error: a file that does not compile is '
        'not judged, and the line says so', () async {
      final project = await baselineProject({
        'lib/broken.dart': "int broken = 'no number';\n",
      });

      final run = await runIn(project, ['baseline', 'update', '--add']);

      expect(run.exitCode, 0);
      expect(baselineOf(project).entries, entriesOfTheFirstDay());
      expect(
        run.out,
        endsWith('''
+- ok Baseline created ----------------------------------------------------------------------------+
| 3 entries * growth record 1 * 1 file not judged                                                  |
| -> Next: commit `assay_baseline.json`.                                                           |
+--------------------------------------------------------------------------------------------------+
'''),
      );
    });

    test('creates a baseline with nothing in it, and no growth record, '
        'when the project has no violation', () async {
      final project = await baselineProject({
        'lib/old.dart': 'int two() => 2;\n',
      });

      final run = await runIn(project, ['baseline', 'update', '--add']);

      expect(run.exitCode, 0);
      expect(
        baselineFileOf(project).readAsStringSync(),
        Baseline.empty.toText(),
      );
      expect(
        run.out,
        endsWith('''
+- ok Baseline created ----------------------------------------------------------------------------+
| 0 entries                                                                                        |
| -> Next: commit `assay_baseline.json`.                                                           |
+--------------------------------------------------------------------------------------------------+
'''),
      );
    });
  });

  group('baseline update --add, in a project with a baseline,', () {
    late String project;

    setUp(() async {
      project = await baselineProject();
      await runIn(project, ['baseline', 'update', '--add']);
    });

    test('adds every violation that is not in the baseline, appends a '
        'second growth record and stamps the added entries with '
        'it', () async {
      writeIn(
        project,
        'lib/old.dart',
        '$firstAssertion$secondAssertion$namedFunction$_thirdAssertion',
      );

      final run = await runIn(project, [
        'baseline',
        'update',
        '--add',
      ], now: _theThirdDay);

      expect(run.exitCode, 0);
      expect(
        baselineFileOf(project).readAsStringSync(),
        Baseline(
          growth: [
            BaselineGrowthRecord(seq: 1, at: theFirstDay, added: 3),
            BaselineGrowthRecord(seq: 2, at: _theThirdDay, added: 1),
          ],
          entries: [
            ...entriesOfTheFirstDay(),
            entryFor('avoid_non_null_assertion', _thirdAssertion, addedIn: 2),
          ],
        ).toText(),
      );
      expect(
        run.out,
        endsWith('''
+- ok Baseline updated ----------------------------------------------------------------------------+
| 4 entries * 1 added * growth record 2                                                            |
| -> Next: commit `assay_baseline.json`.                                                           |
+--------------------------------------------------------------------------------------------------+
'''),
      );
    });

    test('appends no growth record and writes nothing when there is '
        'nothing to add', () async {
      final before = baselineFileOf(project).readAsStringSync();
      final writtenAt = baselineFileOf(project).lastModifiedSync();

      final run = await runIn(project, [
        'baseline',
        'update',
        '--add',
      ], now: _theThirdDay);

      expect(run.exitCode, 0);
      expect(baselineFileOf(project).readAsStringSync(), before);
      expect(baselineFileOf(project).lastModifiedSync(), writtenAt);
      expect(run.out, '''
+- assay baseline update --add --------------------------------------------------------------------+
| Preset  core                                                                                     |
| Rules   2                                                                                        |
| Files   2                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- ok Baseline unchanged --------------------------------------------------------------------------+
| 3 entries                                                                                        |
+--------------------------------------------------------------------------------------------------+
''');
    });

    test('removes what no longer matches and adds what is new in one '
        'run', () async {
      writeIn(
        project,
        'lib/old.dart',
        '$firstAssertion$namedFunction$_thirdAssertion',
      );

      final run = await runIn(project, [
        'baseline',
        'update',
        '--add',
      ], now: _theThirdDay);

      expect(
        run.out,
        endsWith('''
+- ok Baseline updated ----------------------------------------------------------------------------+
| 3 entries * 1 removed * 1 added * growth record 2                                                |
| -> Next: commit `assay_baseline.json`.                                                           |
+--------------------------------------------------------------------------------------------------+
'''),
      );
      expect(baselineOf(project).entries, {
        entryFor('avoid_non_null_assertion', firstAssertion),
        entryFor('report_named_functions', namedFunction),
        entryFor('avoid_non_null_assertion', _thirdAssertion, addedIn: 2),
      });
    });
  });

  group('baseline update', () {
    late String project;

    setUp(() async {
      project = await baselineProject();
      await runIn(project, ['baseline', 'update', '--add']);
    });

    test('removes the entries that no longer match and says how '
        'many', () async {
      writeIn(project, 'lib/old.dart', firstAssertion);

      final run = await runIn(project, ['baseline', 'update']);

      expect(run.exitCode, 0);
      expect(run.out, '''
+- assay baseline update --------------------------------------------------------------------------+
| Preset  core                                                                                     |
| Rules   2                                                                                        |
| Files   2                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- ok Baseline updated ----------------------------------------------------------------------------+
| 1 entry * 2 removed                                                                              |
| -> Next: commit `assay_baseline.json`.                                                           |
+--------------------------------------------------------------------------------------------------+
''');
      expect(baselineOf(project).entries, [
        entryFor('avoid_non_null_assertion', firstAssertion),
      ]);
      expect(baselineOf(project).growth.single.added, 3);
    });

    test('removes from the baseline as its file holds it when the command '
        'writes: what another run added while the engines ran stays, with '
        'its growth record', () async {
      final file = baselineFileOf(project);
      final before = file.readAsStringSync();
      writeIn(project, 'lib/new.dart', _thirdAssertion);
      await runIn(project, ['baseline', 'update', '--add'], now: _theThirdDay);
      final grown = file.readAsStringSync();
      file.writeAsStringSync(before);
      writeIn(project, 'lib/old.dart', firstAssertion);
      final out = StringBuffer();

      final exitCode = await runAssay(
        ['baseline', 'update'],
        CommandEnvironment(
          workingDirectory: project,
          out: out,
          err: StringBuffer(),
          rules: baselineRules,
          now: () => _theThirdDay,
          // The other run writes while the standard analysis command runs.
          secondEngine: (rules) => SecondEngine(
            rules: rules,
            run: (_, _, {required workingDirectory}) async {
              file.writeAsStringSync(grown);
              return (exitCode: 0, stdout: reportOf(const []), stderr: '');
            },
          ),
        ),
      );

      expect(exitCode, 0);
      expect(rowsOfBox('$out', 'ok Baseline updated'), [
        '2 entries * 2 removed',
        '-> Next: commit `assay_baseline.json`.',
      ]);
      expect(baselineOf(project).entries, [
        entryFor(
          'avoid_non_null_assertion',
          _thirdAssertion,
          addedIn: 2,
          file: 'lib/new.dart',
        ),
        entryFor('avoid_non_null_assertion', firstAssertion),
      ]);
      expect(baselineOf(project).growth.map((record) => record.seq), [1, 2]);
    });

    test('adds nothing: a violation that is not in the baseline stays out '
        'of it', () async {
      writeIn(
        project,
        'lib/old.dart',
        '$firstAssertion$secondAssertion$namedFunction$_thirdAssertion',
      );
      final before = baselineFileOf(project).readAsStringSync();

      final run = await runIn(project, ['baseline', 'update']);

      expect(run.exitCode, 0);
      expect(titlesIn(run.out).last, 'ok Baseline unchanged');
      expect(rowsOfBox(run.out, 'ok Baseline unchanged'), ['3 entries']);
      expect(baselineFileOf(project).readAsStringSync(), before);
    });

    test('removes the entries of a file that is gone', () async {
      File(p.join(project, 'lib', 'old.dart')).deleteSync();

      final run = await runIn(project, ['baseline', 'update']);

      expect(
        run.out,
        endsWith('''
+- ok Baseline updated ----------------------------------------------------------------------------+
| 0 entries * 3 removed                                                                            |
| -> Next: commit `assay_baseline.json`.                                                           |
+--------------------------------------------------------------------------------------------------+
'''),
      );
      expect(baselineOf(project).size, 0);
    });

    test('leaves alone the entries of a file that does not compile', () async {
      writeIn(project, 'lib/old.dart', "int broken = 'no number';\n");
      final before = baselineFileOf(project).readAsStringSync();

      final run = await runIn(project, ['baseline', 'update']);

      expect(titlesIn(run.out).last, 'ok Baseline unchanged');
      expect(rowsOfBox(run.out, 'ok Baseline unchanged'), [
        '3 entries * 1 file not judged',
      ]);
      expect(baselineFileOf(project).readAsStringSync(), before);
    });

    test('says that there is no baseline in a project without one, and '
        'creates none', () async {
      final without = await baselineProject();

      final run = await runIn(without, ['baseline', 'update']);

      expect(run.exitCode, 0);
      expect(run.out, '''
+- assay baseline update --------------------------------------------------------------------------+
| Preset  core                                                                                     |
| Rules   2                                                                                        |
| Files   2                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- ! No baseline ----------------------------------------------------------------------------------+
| assay_baseline.json does not exist                                                               |
| -> Next: run `assay baseline update --add` to create one.                                        |
+--------------------------------------------------------------------------------------------------+
''');
      expect(baselineFileOf(without).existsSync(), isFalse);
    });

    test('exits with 2 on a baseline file that cannot be read, and leaves '
        'the file as it is', () async {
      baselineFileOf(project).writeAsStringSync('{"schema": "assay.base');

      for (final arguments in [
        ['baseline', 'update'],
        ['baseline', 'update', '--add'],
      ]) {
        final run = await runIn(project, arguments);

        expect(run.exitCode, 2, reason: '$arguments');
        expect(rowsOfBox(run.out, 'x Configuration errors').take(2), [
          'assay_baseline.json',
          startsWith('  The baseline file cannot be read: it is not JSON ('),
        ], reason: '$arguments');
        expect(
          rowsOfBox(run.out, 'x FAIL').first,
          '1 configuration error * nothing was judged',
          reason: '$arguments',
        );
        expect(
          baselineFileOf(project).readAsStringSync(),
          '{"schema": "assay.base',
        );
      }
    });

    test('exits with 2 on a configuration error and changes '
        'nothing', () async {
      final before = baselineFileOf(project).readAsStringSync();
      writeIn(
        project,
        'analysis_options.yaml',
        'include: package:assay_lints/core.yaml\n'
            'assay:\n'
            '  rules:\n'
            '    no_such_rule:\n'
            '      enabled: false\n',
      );

      final run = await runIn(project, ['baseline', 'update', '--add']);

      expect(run.exitCode, 2);
      expect(
        boxesIn(
          run.out,
        ).firstWhere((box) => box.title == 'x Configuration errors').right,
        '1',
      );
      expect(
        unbroken(unframed(run.out)),
        endsWith(
          'Next: correct the configuration errors, then run '
          '`assay baseline update --add` again. ',
        ),
      );
      expect(baselineFileOf(project).readAsStringSync(), before);
    });

    test('exits with 3 when the baseline file cannot be written, and says '
        'why on standard error', () async {
      writeIn(project, 'lib/old.dart', firstAssertion);
      final file = baselineFileOf(project);
      final before = file.readAsStringSync();
      // A directory that takes no new file takes no new baseline file.
      Process.runSync('chmod', ['a-w', project]);
      addTearDown(() => Process.runSync('chmod', ['u+w', project]));

      final run = await runIn(project, ['baseline', 'update']);

      expect(run.exitCode, 3);
      expect(
        run.err,
        startsWith(
          'assay could not write the baseline to `assay_baseline.json`: ',
        ),
      );
      expect(file.readAsStringSync(), before);
    }, testOn: '!windows');

    test('exits with 2 on an argument, which it does not take', () async {
      final run = await runIn(project, ['baseline', 'update', 'lib']);

      expect(run.exitCode, 2);
      expect(
        run.err,
        startsWith('`baseline update` takes no argument, and was given `lib`.'),
      );
    });
  });

  group('baseline status', () {
    late String project;

    setUp(() async {
      project = await baselineProject();
      await runIn(project, ['baseline', 'update', '--add']);
    });

    test('prints the growth records, the size of the baseline and how many '
        'entries no longer match', () async {
      writeIn(
        project,
        'lib/old.dart',
        '$firstAssertion$secondAssertion$namedFunction$_thirdAssertion',
      );
      await runIn(project, ['baseline', 'update', '--add'], now: _theThirdDay);
      writeIn(project, 'lib/old.dart', '$firstAssertion$_thirdAssertion');

      final run = await runIn(project, ['baseline', 'status']);

      expect(run.exitCode, 0);
      expect(run.out, '''
+- assay baseline status --------------------------------------------------------------------------+
| Preset  core                                                                                     |
| Rules   2                                                                                        |
| Files   2                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- Growth records ----------------------------------------------------------------------------- 2 -+
| #  When                  Added                                                                   |
| ------------------------------                                                                   |
| 1  2026-11-20T12:00:00Z      3                                                                   |
| 2  2026-11-22T09:30:00Z      1                                                                   |
+--------------------------------------------------------------------------------------------------+

+- ! Baseline -------------------------------------------------------------------------------------+
| 4 entries * 2 no longer match                                                                    |
| -> Next: run `assay baseline update` to remove them.                                             |
+--------------------------------------------------------------------------------------------------+
''');
      expect(run.err, isEmpty);
    });

    test('changes nothing, also when entries no longer match', () async {
      writeIn(project, 'lib/old.dart', firstAssertion);
      final before = baselineFileOf(project).readAsStringSync();

      final run = await runIn(project, ['baseline', 'status']);

      expect(
        run.out,
        endsWith('''
+- ! Baseline -------------------------------------------------------------------------------------+
| 3 entries * 2 no longer match                                                                    |
| -> Next: run `assay baseline update` to remove them.                                             |
+--------------------------------------------------------------------------------------------------+
'''),
      );
      expect(baselineFileOf(project).readAsStringSync(), before);
    });

    test('says so when every entry matches, and has no next step', () async {
      final run = await runIn(project, ['baseline', 'status']);

      expect(run.exitCode, 0);
      expect(run.out, '''
+- assay baseline status --------------------------------------------------------------------------+
| Preset  core                                                                                     |
| Rules   2                                                                                        |
| Files   2                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- Growth records ----------------------------------------------------------------------------- 1 -+
| #  When                  Added                                                                   |
| ------------------------------                                                                   |
| 1  2026-11-20T12:00:00Z      3                                                                   |
+--------------------------------------------------------------------------------------------------+

+- ok Baseline ------------------------------------------------------------------------------------+
| 3 entries * 0 no longer match                                                                    |
+--------------------------------------------------------------------------------------------------+
''');
    });

    test('counts one entry that no longer matches in the singular, and '
        'counts apart the entries it could not judge', () async {
      writeIn(project, 'lib/old.dart', "int broken = 'no number';\n");
      writeIn(
        project,
        'lib/clean.dart',
        '$_thirdAssertion${'int one() => 1;\n'}',
      );
      await runIn(project, ['baseline', 'update', '--add'], now: _theThirdDay);
      writeIn(project, 'lib/clean.dart', 'int one() => 1;\n');

      final run = await runIn(project, ['baseline', 'status']);

      expect(
        run.out,
        endsWith('''
+- ! Baseline -------------------------------------------------------------------------------------+
| 4 entries * 1 no longer matches * 3 not judged                                                   |
| -> Next: run `assay baseline update` to remove it.                                               |
+--------------------------------------------------------------------------------------------------+
'''),
      );
    });

    test('draws the same lines for a terminal, with its marks', () async {
      writeIn(project, 'lib/old.dart', firstAssertion);

      final run = await runIn(project, [
        'baseline',
        'status',
        '--color=always',
      ]);

      expect(run.out, contains('\x1B['));
      expect(withoutColour(run.out), '''
╭─ assay baseline status ──────────────────────────────────────────────────────────────────────────╮
│ Preset  core                                                                                     │
│ Rules   2                                                                                        │
│ Files   2                                                                                        │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Growth records ───────────────────────────────────────────────────────────────────────────── 1 ─╮
│ #  When                  Added                                                                   │
│ ──────────────────────────────                                                                   │
│ 1  2026-11-20T12:00:00Z      3                                                                   │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ ! Baseline ─────────────────────────────────────────────────────────────────────────────────────╮
│ 3 entries · 2 no longer match                                                                    │
│ → Next: run `assay baseline update` to remove them.                                              │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯
''');
    });

    test('says that there is no baseline in a project without one', () async {
      final without = await baselineProject();

      final run = await runIn(without, ['baseline', 'status']);

      expect(run.exitCode, 0);
      expect(run.out, '''
+- assay baseline status --------------------------------------------------------------------------+
| Preset  core                                                                                     |
| Rules   2                                                                                        |
| Files   2                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- ! No baseline ----------------------------------------------------------------------------------+
| assay_baseline.json does not exist                                                               |
| -> Next: run `assay baseline update --add` to create one.                                        |
+--------------------------------------------------------------------------------------------------+
''');
    });

    test('exits with 2 on a baseline file of another schema version, and '
        'names the version it reads', () async {
      baselineFileOf(project).writeAsStringSync(
        '{"schema": "assay.baseline/2", "growth": [], "entries": []}\n',
      );

      final run = await runIn(project, ['baseline', 'status']);

      expect(run.exitCode, 2);
      expect(
        unbroken(unframed(run.out)),
        contains(
          'assay_baseline.json The baseline file cannot be read: it is '
          'written as `assay.baseline/2`, and this version of assay reads '
          '`assay.baseline/1`. ',
        ),
      );
    });

    for (final width in [60, 100, 120]) {
      for (final form in formsOnATerminal) {
        test('makes every line of a box as wide as its frame on a terminal '
            'of $width columns, in the form ${form.name}', () async {
          writeIn(project, 'lib/old.dart', firstAssertion);

          final run = await runOnATerminal(
            project,
            ['baseline', 'status', '--color', form.colour],
            columns: width,
            noColour: form.noColour,
          );

          expectBoxesOfWidth(run.out, width);
        });
      }
    }
  });

  group('baseline update, when standard output is closed,', () {
    /// Runs the program in [project] with a standard output that takes
    /// nothing, and gives its exit code and what it wrote on standard
    /// error.
    Future<({int exitCode, String err})> runClosed(
      String project,
      List<String> arguments,
    ) async {
      final err = StringBuffer();
      final exitCode = await runAssay(
        arguments,
        CommandEnvironment(
          workingDirectory: project,
          out: IOSink(_Closed()),
          err: err,
          rules: baselineRules,
          now: () => theFirstDay,
          secondEngine: (rules) => SecondEngine(
            rules: rules,
            run: RecordedRuns(stdout: reportOf(const [])).run,
          ),
        ),
      );
      return (exitCode: exitCode, err: '$err');
    }

    test('does not end as if all were said where it wrote the baseline '
        'file: it names the file on standard error, with what it did to '
        'it, and ends with the exit code of a program that could not '
        'run', () async {
      final created = await baselineProject();
      final updated = await baselineProject();
      await runIn(updated, ['baseline', 'update', '--add']);
      writeIn(updated, 'lib/old.dart', '$firstAssertion$namedFunction');

      final creating = await runClosed(created, [
        'baseline',
        'update',
        '--add',
      ]);
      final updating = await runClosed(updated, ['baseline', 'update']);

      expect(creating.exitCode, 3);
      expect(
        creating.err,
        'assay baseline update --add: `assay_baseline.json` was created, '
        'and that could not be reported: standard output is closed.\n',
      );
      expect(baselineOf(created).entries, entriesOfTheFirstDay());
      expect(updating.exitCode, 3);
      expect(
        updating.err,
        'assay baseline update: `assay_baseline.json` was updated, and '
        'that could not be reported: standard output is closed.\n',
      );
      expect(baselineOf(updated).size, 2);
    });

    test('ends with the exit code it has earned, and says nothing, where '
        'it wrote no file: a baseline that is as it was, a project '
        'without one, and the status', () async {
      final project = await baselineProject();
      final without = await baselineProject();
      await runIn(project, ['baseline', 'update', '--add']);
      final before = baselineFileOf(project).readAsStringSync();

      final runs = [
        await runClosed(project, ['baseline', 'update']),
        await runClosed(project, ['baseline', 'status']),
        await runClosed(without, ['baseline', 'update']),
      ];

      for (final run in runs) {
        expect(run.exitCode, 0);
        expect(run.err, isEmpty);
      }
      expect(baselineFileOf(project).readAsStringSync(), before);
      expect(baselineFileOf(without).existsSync(), isFalse);
    });
  });

  group('baseline', () {
    test('exits with 2 without the name of what to do, and names its two '
        'commands', () async {
      final project = await baselineProject();

      final run = await runIn(project, ['baseline']);

      expect(run.exitCode, 2);
      expect(run.err, contains('status'));
      expect(run.err, contains('update'));
      expect(baselineFileOf(project).existsSync(), isFalse);
    });

    test('is among the commands the program names', () async {
      final project = await baselineProject();

      final run = await runIn(project, ['--help']);

      expect(run.exitCode, 0);
      expect(run.out, contains('  baseline '));
    });
  });
}

/// What takes the writes of a standard output that is closed: each fails,
/// as a write to a descriptor that is closed does.
final class _Closed implements StreamConsumer<List<int>> {
  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await stream.drain<void>();
    throw const FileSystemException('Bad file descriptor');
  }

  @override
  Future<void> close() async {}
}
