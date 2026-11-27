/// The command `gate` in a project with a baseline, with assay's own engine
/// for real and a standard analysis command that is recorded: the project
/// judgement honours the baseline, removes what no longer matches and
/// prints the size and the growth of the baseline; on a change the baseline
/// does not apply to a changed file, and a change that adds entries to it
/// fails the gate. The same with the real standard analysis command is in
/// `gate_command_fixture_test.dart`.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/listed_change.dart';
import '../support/standard_analysis.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';
import '../support/violations.dart';

const _asJson = ['--reporter', 'json'];

/// The arguments of `gate` that judge the change of the project at [root]
/// since its mark, with the JSON reporter.
List<String> _ofChange(String root) => [
  '--scope',
  'changed',
  ...changeOptions(root),
  '--reporter',
  'json',
];

/// A file whose future nobody awaits: a violation of the SDK lint
/// `unawaited_futures`, which [_analysisOf] reports as blocking, at 4:3.
const _unawaited =
    'Future<void> save() async {}\n'
    '\n'
    'Future<void> run() async {\n'
    '  save();\n'
    '}\n';

/// The same file with the future awaited.
const _awaited =
    'Future<void> save() async {}\n'
    '\n'
    'Future<void> run() async {\n'
    '  await save();\n'
    '}\n';

/// Another function with one violation of the blocking rule
/// `avoid_non_null_assertion`.
const _anotherAssertion = 'int sizeOf(List<int>? all) => all!.length;\n';

/// The moment the baseline of a test is created at: two days before the
/// gate runs.
final _theDayOfTheBaseline = DateTime.utc(2026, 11, 20, 12);

/// The files of a project with a blocking violation of a rule of assay in
/// `lib/old.dart`, a blocking violation of an SDK lint in
/// `lib/saving.dart`, and none in `lib/clean.dart`.
Map<String, String> _files() => {
  ...publishablePackage,
  'analysis_options.yaml': adoptsCore,
  'lib/old.dart': assertion,
  'lib/saving.dart': _unawaited,
  'lib/clean.dart': 'int one() => 1;\n',
};

/// What the standard analysis command reports in the project at [root]:
/// the violation of the SDK lint in `lib/saving.dart` while it starts with
/// [_unawaited]. Once it was fixed, or is gone, it has none.
RecordedRuns _analysisOf(String root) => RecordedRuns(
  stdout: reportOf([
    if (File(p.join(root, 'lib', 'saving.dart')) case final onDisk
        when onDisk.existsSync() &&
            onDisk.readAsStringSync().startsWith(_unawaited))
      diagnostic(
        code: 'unawaited_futures',
        file: onDisk.path,
        severity: 'WARNING',
        at: rangeAt(4, 3, 7),
      ),
  ]),
);

/// Runs `baseline update --add` in the project at [root], on the day
/// [at], and expects that it ran.
Future<void> _updateBaseline(String root, {DateTime? at}) async {
  final run = await runProgram(
    root,
    ['baseline', 'update', '--add'],
    setup: RunSetup(
      analysis: _analysisOf(root),
      now: at ?? _theDayOfTheBaseline,
    ),
  );
  expect(run.err, isEmpty);
  expect(run.exitCode, 0);
}

/// Runs `gate` with [arguments] in the project at [root].
Future<GateRunOutcome> _gate(String root, List<String> arguments) =>
    runGate(root, arguments, setup: RunSetup(analysis: _analysisOf(root)));

/// The baseline file of the project at [root].
File _baselineFile(String root) => File(p.join(root, Baseline.fileName));

/// The baseline that the baseline file of the project at [root] holds.
Baseline _baselineOf(String root) =>
    Baseline.parse(_baselineFile(root).readAsStringSync());

/// The entries of the baseline of the project at [root], each as
/// `<rule> <file>`.
List<String> _entriesOf(String root) => [
  for (final entry in _baselineOf(root).entries) '${entry.rule} ${entry.file}',
];

/// What [result], a result as the JSON reporter writes it, says of each
/// violation: what the baseline holds of it, its rule and its file.
List<String> _baselineOfEach(Map<String, Object?>? result) => [
  for (final violation in result?['violations'] as List<Object?>? ?? const [])
    if (violation case {
      'rule': final String rule,
      'file': final String file,
      'baseline': final Object? baseline,
    })
      '$baseline $rule $file',
];

/// Writes [content] to the file of the project at [root] at [file], and
/// records the touch in the change of the project.
void _writesInChange(String root, String file, String content) {
  writeFile(root, file, content);
  touched(root, file);
}

/// The line of the entry that [_addEntryByHand] writes.
const _entryLine = 'int one(int? value) => value!;';

/// Writes the baseline of the project at [root] with an entry more, as an
/// edit of the file or a shell command writes it, which no list of changes names: the
/// entry of a violation of the blocking rule on the line [_entryLine] of
/// `lib/clean.dart`, a file that is there and that no test changes, with
/// no growth record and no stamp.
void _addEntryByHand(String root) {
  final baseline = _baselineOf(root);
  _baselineFile(root).writeAsStringSync(
    Baseline(
      growth: baseline.growth,
      entries: [
        ...baseline.entries,
        BaselineEntry(
          fingerprint: Fingerprint(
            rule: 'avoid_non_null_assertion',
            file: 'lib/clean.dart',
            lineDigest: lineDigestOf(_entryLine),
            ordinal: 0,
          ),
        ),
      ],
    ).toText(),
  );
}

/// Writes the baseline of the project at [root] without the entries of
/// [file], as an edit of the baseline file writes it.
void _removeEntriesByHand(String root, String file) {
  final baseline = _baselineOf(root);
  _baselineFile(root).writeAsStringSync(
    Baseline(
      growth: baseline.growth,
      entries: baseline.entries.where((entry) => entry.file != file),
    ).toText(),
  );
}

/// A project whose baseline, made two days before, holds the violations in
/// `lib/old.dart` and `lib/saving.dart`, and to which `lib/legacy.dart`
/// was added since with a blocking violation that the baseline does not
/// hold. Without [withBaseline] it has no baseline file.
Future<String> _projectWithLegacy({bool withBaseline = true}) async {
  final root = await temporaryProject(_files());
  if (withBaseline) await _updateBaseline(root);
  writeFile(root, 'lib/legacy.dart', _anotherAssertion);
  return root;
}

/// A change of a project since its mark, and how a file is changed in it
/// so that the gate sees the change.
typedef _Change = ({
  String root,
  void Function(String file, String content) write,
});

/// The change since a mark taken now in a project as [_projectWithLegacy]
/// makes it, all of it committed in a throwaway repository: the changed
/// files come from git, and what the baseline was before the change is
/// its file at the commit of the mark.
Future<_Change> _inARepository({bool withBaseline = true}) async {
  final root = await _projectWithLegacy(withBaseline: withBaseline);
  ThrowawayRepository.at(root).commit();
  await startChange(root);
  return (
    root: root,
    write: (String file, String content) => writeFile(root, file, content),
  );
}

/// The change since a mark taken now in a project as [_projectWithLegacy]
/// makes it, in no repository: the changed files come from the list of
/// changes, and what the baseline was before the change is the baseline
/// mark.
Future<_Change> _inNoRepository({bool withBaseline = true}) async {
  final root = await _projectWithLegacy(withBaseline: withBaseline);
  await startChange(root);
  return (
    root: root,
    write: (String file, String content) =>
        _writesInChange(root, file, content),
  );
}

/// The baseline file of the project at [root] as `baseline update --add`
/// writes it there today, with an entry for the violation in
/// `lib/legacy.dart` under a growth record of its own. The file is left as
/// it was: the text is what another run of assay writes later.
Future<String> _baselineWithLegacy(String root) async {
  final file = _baselineFile(root);
  final before = file.readAsStringSync();
  await _updateBaseline(root, at: theDayOfTheGate);
  final grown = file.readAsStringSync();
  file.writeAsStringSync(before);
  return grown;
}

/// A run of the gate in the project at [root] during which [meanwhile]
/// happens: while the standard analysis command runs, and so after the
/// gate has read the baseline and before it writes it.
RunSetup _while(String root, void Function() meanwhile) => RunSetup(
  secondEngine: (rules) => SecondEngine(
    rules: rules,
    run: (executable, arguments, {required workingDirectory}) {
      meanwhile();
      return _analysisOf(
        root,
      ).run(executable, arguments, workingDirectory: workingDirectory);
    },
  ),
);

void main() {
  group('gate --scope project, in a project whose baseline holds the '
      'violations of both engines,', () {
    late String root;

    setUp(() async {
      root = await temporaryProject(_files());
      await _updateBaseline(root);
    });

    test('passes: a violation whose fingerprint is in the baseline is '
        'known and does not fail the gate, whichever engine found '
        'it', () async {
      final before = _baselineFile(root).readAsStringSync();

      final run = await _gate(root, _asJson);

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(run.result, containsPair('verdict', 'pass'));
      expect(_baselineOfEach(run.result), [
        'known avoid_non_null_assertion lib/old.dart',
        'known unawaited_futures lib/saving.dart',
      ]);
      expect(run.result?['summary'], containsPair('inBaseline', 2));
      expect(run.result?['summary'], containsPair('blocking', 2));
      expect(_baselineFile(root).readAsStringSync(), before);
    });

    test('fails on a blocking violation that is not in the baseline, and '
        'says of each violation whether the baseline knows it', () async {
      writeFile(root, 'lib/new.dart', _anotherAssertion);

      final run = await _gate(root, _asJson);

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['blocking_violation']));
      expect(_baselineOfEach(run.result), [
        'new avoid_non_null_assertion lib/new.dart',
        'known avoid_non_null_assertion lib/old.dart',
        'known unawaited_futures lib/saving.dart',
      ]);
    });

    test('fails on a file that does not compile, whatever the baseline '
        'holds of it: a compile error is never in the baseline, and the '
        'entry of a file that is not judged stays', () async {
      writeFile(root, 'lib/old.dart', '$doesNotCompile$assertion');
      final before = _baselineFile(root).readAsStringSync();

      final run = await _gate(root, _asJson);

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['compile_error']));
      expect(run.result?['baseline'], containsPair('removedNow', 0));
      expect(_baselineFile(root).readAsStringSync(), before);
    });

    test('writes the state of the baseline: its file, its size, what the '
        'run removed and its growth records', () async {
      final run = await _gate(root, _asJson);

      expect(run.result?['baseline'], {
        'file': 'assay_baseline.json',
        'size': 2,
        'removedNow': 0,
        'growth': [
          {'seq': 1, 'at': '2026-11-20T12:00:00Z', 'added': 2},
        ],
      });
    });

    test('removes the entries that no longer match as it runs, of either '
        'engine, and removes nothing at the next run', () async {
      writeFile(root, 'lib/old.dart', assertionFixed);
      writeFile(root, 'lib/saving.dart', _awaited);

      final run = await _gate(root, _asJson);
      final again = await _gate(root, _asJson);

      expect(run.exitCode, 0);
      expect(run.result?['baseline'], containsPair('removedNow', 2));
      expect(run.result?['baseline'], containsPair('size', 0));
      expect(_baselineOf(root).entries, isEmpty);
      // The growth records say what was added once, and stay.
      expect(_baselineOf(root).growth, hasLength(1));
      expect(again.result?['baseline'], containsPair('removedNow', 0));
    });

    test('removes the entry of a file that is gone, and never adds one: a '
        'violation that is not in the baseline stays out of it', () async {
      deleteFile(root, 'lib/saving.dart');
      writeFile(root, 'lib/new.dart', _anotherAssertion);

      final run = await _gate(root, _asJson);

      expect(run.exitCode, 1);
      expect(run.result?['baseline'], containsPair('removedNow', 1));
      expect(_entriesOf(root), ['avoid_non_null_assertion lib/old.dart']);
    });

    test('an entry once removed is not matched again by a violation that '
        'returns', () async {
      writeFile(root, 'lib/old.dart', assertionFixed);
      await _gate(root, _asJson);
      writeFile(root, 'lib/old.dart', assertion);

      final run = await _gate(root, _asJson);

      expect(run.exitCode, 1);
      expect(_baselineOfEach(run.result), [
        'new avoid_non_null_assertion lib/old.dart',
        'known unawaited_futures lib/saving.dart',
      ]);
    });

    test('prints the size of the baseline, what the run removed and the '
        'growth records of the file, in a project in no '
        'repository', () async {
      writeFile(root, 'lib/old.dart', assertionFixed);

      final run = await _gate(root, const []);

      expect(run.exitCode, 0);
      expect(
        boxesIn(run.out).firstWhere((box) => box.title == 'Baseline').right,
        '1 entry',
      );
      expect(rowsOfBox(run.out, 'Baseline'), [
        'Removed in this run  1 entry that no longer matches',
        '',
        'Growth record  Time                  Added',
        '------------------------------------------',
        '            1  2026-11-20T12:00:00Z      2',
      ]);
      expect(
        rowsOfBox(run.out, 'ok PASS').first,
        '0 blocking * 0 advisory * 0 of 3 files * 1 in the baseline',
      );
      expect(
        rowsOfBox(
          fullReportOf(root, '.dart_tool/assay/reports/gate-project.txt'),
          'Baseline',
        ).first,
        'Removed in this run  1 entry that no longer matches',
      );
    });

    test('leaves the known violations out of what it prints and counts '
        'them in the verdict, which names the full report, and lists each of '
        'them in the full report, marked', () async {
      final run = await _gate(root, const []);

      expect(run.exitCode, 0);
      expect(titlesIn(run.out), ['assay gate', 'Baseline', 'ok PASS']);
      expect(
        rowsOfBox(run.out, 'assay gate').last,
        'Files   3 in the whole project',
      );
      expect(
        rowsOfBox(run.out, 'ok PASS')[1],
        '! 2 known violations  in the baseline * listed in '
        '.dart_tool/assay/reports/gate-project.txt',
      );
      final report = fullReportOf(
        root,
        '.dart_tool/assay/reports/gate-project.txt',
      );
      expect(report, isNot(contains('known violation')));
      expect(
        unbroken(unframed(report)),
        stringContainsInOrder([
          'lib/old.dart',
          'avoid_non_null_assertion blocking in the baseline ',
          'lib/saving.dart',
          'unawaited_futures blocking in the baseline ',
          '0 blocking * 0 advisory * 2 of 3 files * 2 in the baseline ',
        ]),
      );
    });

    test('exits with 2 on a baseline file that cannot be read, judges '
        'nothing and leaves the file as it is', () async {
      _baselineFile(root).writeAsStringSync('not a baseline');

      final run = await _gate(root, _asJson);

      expect(run.exitCode, 2);
      expect(
        run.result,
        containsPair('failedBecause', ['configuration_error']),
      );
      expect((run.result?['config'] as Map<String, Object?>?)?['errors'], [
        {
          'file': 'assay_baseline.json',
          'key': null,
          'message': startsWith('The baseline file cannot be read: '),
        },
      ]);
      expect(filesOf(run.result), isEmpty);
      expect(_baselineFile(root).readAsStringSync(), 'not a baseline');
    });

    test('exits with 3 when the baseline file cannot be written, says why '
        'on standard error and shows the verdict, and leaves the file as '
        'it is', () async {
      writeFile(root, 'lib/old.dart', assertionFixed);
      final before = _baselineFile(root).readAsStringSync();
      // The full report is written below this directory, which exists.
      Directory(
        p.join(root, '.dart_tool', 'assay', 'reports'),
      ).createSync(recursive: true);
      // A directory that takes no new file takes no new baseline file.
      Process.runSync('chmod', ['a-w', root]);
      addTearDown(() => Process.runSync('chmod', ['u+w', root]));

      final run = await _gate(root, _asJson);

      expect(run.exitCode, 3);
      expect(
        run.err,
        allOf(
          startsWith(
            'assay could not write the baseline to `assay_baseline.json`: ',
          ),
          endsWith(
            'ok PASS  0 blocking * 0 advisory * 0 of 3 files * 1 in the '
            'baseline\n',
          ),
        ),
      );
      expect(run.result?['baseline'], containsPair('removedNow', 0));
      expect(run.result?['baseline'], containsPair('size', 2));
      expect(_baselineFile(root).readAsStringSync(), before);
    }, testOn: '!windows');

    test('what a write needs besides the baseline file is kept under '
        '`.dart_tool/assay/`, its lock and the new text before it is in '
        'place: no file is left beside the baseline, also when the write '
        'fails', () async {
      writeFile(root, 'lib/old.dart', assertionFixed);
      List<String> besideTheBaseline() => [
        for (final entity in Directory(root).listSync())
          if (p.basename(entity.path).startsWith(Baseline.fileName))
            p.basename(entity.path),
      ];
      Directory(
        p.join(root, '.dart_tool', 'assay', 'reports'),
      ).createSync(recursive: true);
      Process.runSync('chmod', ['a-w', root]);
      addTearDown(() => Process.runSync('chmod', ['u+w', root]));

      final failed = await _gate(root, _asJson);
      Process.runSync('chmod', ['u+w', root]);
      final written = await _gate(root, _asJson);

      expect(failed.exitCode, 3);
      expect(written.exitCode, 0);
      expect(written.result?['baseline'], containsPair('removedNow', 1));
      expect(besideTheBaseline(), [Baseline.fileName]);
      expect(
        [
          for (final entity in Directory(
            p.join(root, '.dart_tool', 'assay'),
          ).listSync())
            if (entity is File) p.basename(entity.path),
        ],
        ['baseline.lock'],
      );
    }, testOn: '!windows');
  });

  group('the gate removes from the baseline as its file holds it at that '
      'moment, so what was added to the file while the gate judged '
      'stays:', () {
    test('in the project judgement the entry and the growth record that '
        '`baseline update --add` wrote meanwhile are kept, and the '
        'violation it recorded is known', () async {
      final root = await _projectWithLegacy();
      final grown = await _baselineWithLegacy(root);
      writeFile(root, 'lib/old.dart', assertionFixed);

      final run = await runGate(
        root,
        _asJson,
        setup: _while(root, () => _baselineFile(root).writeAsStringSync(grown)),
      );

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(run.result?['baseline'], containsPair('removedNow', 1));
      expect(run.result?['baseline'], containsPair('size', 2));
      expect(_entriesOf(root), [
        'avoid_non_null_assertion lib/legacy.dart',
        'unawaited_futures lib/saving.dart',
      ]);
      expect(_baselineOf(root).growth.map((record) => record.seq), [1, 2]);
    });

    test('on a change they are kept as well, and fail the gate as growth '
        'of the baseline: what was added during the run is reported, not '
        'erased', () async {
      final change = await _inARepository();
      final grown = await _baselineWithLegacy(change.root);
      change.write('lib/old.dart', assertionFixed);

      final run = await runGate(
        change.root,
        _ofChange(change.root),
        setup: _while(
          change.root,
          () => _baselineFile(change.root).writeAsStringSync(grown),
        ),
      );

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['baseline_growth']));
      expect(run.result?['baseline'], containsPair('removedNow', 1));
      expect(_entriesOf(change.root), [
        'avoid_non_null_assertion lib/legacy.dart',
        'unawaited_futures lib/saving.dart',
      ]);
      expect(_baselineOf(change.root).growth.map((record) => record.seq), [
        1,
        2,
      ]);
    });

    test('a baseline file that is gone by then is not written anew', () async {
      final root = await _projectWithLegacy();
      writeFile(root, 'lib/old.dart', assertionFixed);

      final run = await runGate(
        root,
        _asJson,
        setup: _while(root, () => _baselineFile(root).deleteSync()),
      );

      expect(run.err, isEmpty);
      expect(run.result?['baseline'], containsPair('removedNow', 0));
      expect(_baselineFile(root).existsSync(), isFalse);
    });
  });

  group('gate --scope project, in a project with no baseline file,', () {
    test('fails on every blocking violation, writes no baseline and says '
        'nothing of one', () async {
      final root = await temporaryProject(_files());

      final run = await _gate(root, _asJson);
      final console = await _gate(root, const []);

      expect(run.exitCode, 1);
      expect(run.result, isNot(contains('baseline')));
      expect(_baselineOfEach(run.result), [
        'null avoid_non_null_assertion lib/old.dart',
        'null unawaited_futures lib/saving.dart',
      ]);
      expect(console.out, isNot(contains('Baseline')));
      expect(_baselineFile(root).existsSync(), isFalse);
    });
  });

  group('gate --scope project, in a project in a repository, prints the '
      'growth of the baseline against the previous commit:', () {
    /// A repository whose first commit holds the project with its
    /// baseline.
    Future<ThrowawayRepository> repositoryWithBaseline() async {
      final root = await temporaryProject(_files());
      await _updateBaseline(root);
      return ThrowawayRepository.at(root)..commit('Adopt assay');
    }

    test('the entries that are in the baseline now and were not in the '
        'commit before the one that is checked out, each under its growth '
        'record', () async {
      final repository = await repositoryWithBaseline();
      final adopted = repository.currentCommit;
      repository.write('lib/new.dart', _anotherAssertion);
      await _updateBaseline(repository.root, at: theDayOfTheGate);
      repository.commit('Record a violation');

      final run = await _gate(repository.root, const []);

      expect(run.exitCode, 0);
      expect(rowsOfBox(run.out, 'Baseline'), [
        'Removed in this run  none',
        'Added since          the previous commit '
            '${adopted.substring(0, 12)}: 1 entry',
      ]);
      expect(rowsOfBox(run.out, 'Baseline growth').skip(2), [
        'growth record 2 of 2026-11-22T10:00:00.000Z, 1 entry added',
        'lib/new.dart  avoid_non_null_assertion',
      ]);
      expect(
        rowsOfBox(run.out, 'ok PASS').first,
        '0 blocking * 0 advisory * 0 of 4 files * 3 in the baseline',
      );
    });

    test('none when the commit that is checked out left the baseline as '
        'it was, and growth never fails the project judgement', () async {
      final repository = await repositoryWithBaseline();
      final adopted = repository.currentCommit;
      repository
        ..write('lib/clean.dart', 'int one() => 1;\nint two() => 2;\n')
        ..commit('Add a function');

      final run = await _gate(repository.root, const []);

      expect(run.exitCode, 0);
      expect(
        rowsOfBox(run.out, 'Baseline').last,
        'Added since          the previous commit '
        '${adopted.substring(0, 12)}: none',
      );
      expect(run.out, isNot(contains('Baseline growth')));
    });

    test('every entry when the commit before had no baseline file, and '
        'the gate passes all the same', () async {
      final root = await temporaryProject(_files());
      final repository = ThrowawayRepository.at(root)..commit('Before assay');
      await _updateBaseline(root);
      repository.commit('Adopt assay');

      final run = await _gate(root, _asJson);
      final console = await _gate(root, const []);

      expect(run.exitCode, 0);
      expect(run.result, containsPair('failedBecause', isEmpty));
      expect(
        rowsOfBox(console.out, 'Baseline').last,
        allOf(
          startsWith('Added since          the previous commit '),
          endsWith(': 2 entries'),
        ),
      );
      expect(
        boxesIn(
          console.out,
        ).firstWhere((box) => box.title == 'Baseline growth').right,
        '2 entries',
      );
    });

    test('the growth records of the file where the commit that is checked '
        'out has none before it', () async {
      final repository = await repositoryWithBaseline();

      final run = await _gate(repository.root, const []);

      expect(run.exitCode, 0);
      expect(rowsOfBox(run.out, 'Baseline'), [
        'Removed in this run  none',
        '',
        'Growth record  Time                  Added',
        '------------------------------------------',
        '            1  2026-11-20T12:00:00Z      2',
      ]);
    });
  });

  for (final (place, start, before) in [
    ('a repository', _inARepository, 'its file at the commit of the mark'),
    ('no repository', _inNoRepository, 'the baseline mark'),
  ]) {
    group('gate --scope changed, in a project in $place, where the '
        'baseline before the change is $before,', () {
      test('fails on a blocking violation in a changed file that the '
          'baseline knows, of either engine, and its line in the message '
          'says that it is in the baseline and blocks because its file '
          'was changed', () async {
        final change = await start();
        change
          ..write('lib/old.dart', '$assertion\nint two() => 2;\n')
          ..write('lib/saving.dart', '$_unawaited\nint three() => 3;\n');
        final before = _baselineFile(change.root).readAsStringSync();

        final run = await _gate(change.root, _ofChange(change.root));

        expect(run.err, isEmpty);
        expect(run.exitCode, 1);
        expect(
          run.result,
          containsPair('failedBecause', ['blocking_violation']),
        );
        // The baseline does not apply to a violation of a rule on a
        // change, and the result says so of each.
        expect(_baselineOfEach(run.result), [
          'null avoid_non_null_assertion lib/old.dart',
          'null unawaited_futures lib/saving.dart',
        ]);
        expect(run.result?['summary'], containsPair('inBaseline', 2));
        expect(_baselineFile(change.root).readAsStringSync(), before);
      });

      test('fails with baseline_growth on entries that baseline update '
          '--add added, names their growth record and says what to do; '
          'once the entries are removed again it passes', () async {
        final change = await start();
        final before = _baselineFile(change.root).readAsStringSync();
        await _updateBaseline(change.root, at: theDayOfTheGate);

        final grown = await _gate(change.root, _ofChange(change.root));
        _baselineFile(change.root).writeAsStringSync(before);
        final restored = await _gate(change.root, _ofChange(change.root));

        expect(grown.exitCode, 1);
        expect(
          grown.result,
          containsPair('failedBecause', ['baseline_growth']),
        );
        expect(restored.exitCode, 0);
        expect(restored.result, containsPair('failedBecause', isEmpty));
      });

      test('fails with baseline_growth on an entry that an edit of the '
          'baseline file added, which no list of changes named and no growth record '
          'names', () async {
        final change = await start();
        _addEntryByHand(change.root);

        final run = await _gate(change.root, _ofChange(change.root));

        expect(run.exitCode, 1);
        expect(run.result, containsPair('failedBecause', ['baseline_growth']));
      });

      test('passes when entries were removed from the baseline file by '
          'hand: removing is never growth', () async {
        final change = await start();
        _removeEntriesByHand(change.root, 'lib/old.dart');

        final run = await _gate(change.root, _ofChange(change.root));

        expect(run.exitCode, 0);
        expect(run.result, containsPair('failedBecause', isEmpty));
        expect(_entriesOf(change.root), ['unawaited_futures lib/saving.dart']);
      });

      test('removes the entry of a violation that the change fixed, as it '
          'runs, and passes: removing by the gate is never growth, and the '
          'entries of the files it did not judge stay', () async {
        final change = await start();
        change.write('lib/old.dart', assertionFixed);

        final run = await _gate(change.root, _ofChange(change.root));
        final again = await _gate(change.root, _ofChange(change.root));

        expect(run.exitCode, 0);
        expect(run.result?['baseline'], containsPair('removedNow', 1));
        expect(run.result?['baseline'], containsPair('size', 1));
        expect(_entriesOf(change.root), ['unawaited_futures lib/saving.dart']);
        expect(again.exitCode, 0);
        expect(again.result?['baseline'], containsPair('removedNow', 0));
      });

      test('passes once the violation is fixed whose entry the change '
          'added: the gate removes the entry itself, and what it removed '
          'is not growth', () async {
        final change = await start();
        change.write('lib/new.dart', assertion);
        await _updateBaseline(change.root, at: theDayOfTheGate);
        final recorded = await _gate(change.root, _ofChange(change.root));
        change.write('lib/new.dart', assertionFixed);
        _removeEntriesByHand(change.root, 'lib/legacy.dart');

        final fixed = await _gate(change.root, _ofChange(change.root));

        expect(recorded.exitCode, 1);
        expect(
          recorded.result,
          containsPair('failedBecause', [
            'blocking_violation',
            'baseline_growth',
          ]),
        );
        expect(fixed.exitCode, 0);
        expect(fixed.result?['baseline'], containsPair('removedNow', 1));
        expect(_entriesOf(change.root), [
          'avoid_non_null_assertion lib/old.dart',
          'unawaited_futures lib/saving.dart',
        ]);
      });

      test('fails with baseline_growth when the project had no baseline '
          'file and the change created one with entries', () async {
        final change = await start(withBaseline: false);
        await _updateBaseline(change.root, at: theDayOfTheGate);

        final run = await _gate(change.root, _ofChange(change.root));

        expect(run.exitCode, 1);
        expect(run.result, containsPair('failedBecause', ['baseline_growth']));
      });

      test('passes when the change created a baseline file with no '
          'entry', () async {
        final change = await start(withBaseline: false);
        _baselineFile(change.root).writeAsStringSync(Baseline.empty.toText());

        final run = await _gate(change.root, _ofChange(change.root));

        expect(run.exitCode, 0);
        expect(run.result?['baseline'], containsPair('size', 0));
      });

      test('exits with 2 on a baseline file that cannot be read, and '
          'judges nothing', () async {
        final change = await start();
        change.write('lib/old.dart', '$assertion\nint two() => 2;\n');
        _baselineFile(change.root).writeAsStringSync('not a baseline');

        final run = await _gate(change.root, _ofChange(change.root));

        expect(run.exitCode, 2);
        expect(
          run.result,
          containsPair('failedBecause', ['configuration_error']),
        );
        expect(filesOf(run.result), isEmpty);
      });
    });
  }

  group('gate --scope changed, in a project in a repository,', () {
    test('fails with baseline_growth on entries that the change '
        'committed: the baseline is compared with its file at the '
        'commit of the mark, before a commit and after it', () async {
      final change = await _inARepository();
      await _updateBaseline(change.root, at: theDayOfTheGate);
      ThrowawayRepository.at(change.root).commit('Record the violation');

      final run = await _gate(change.root, _ofChange(change.root));

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['baseline_growth']));
    });

    test('does not know what the change added where the baseline file at '
        'the commit of the mark cannot be read: no entry counts as added, and '
        'the run says so', () async {
      final root = await _projectWithLegacy();
      final baseline = _baselineFile(root).readAsStringSync();
      _baselineFile(root).writeAsStringSync('not a baseline');
      ThrowawayRepository.at(root).commit();
      await startChange(root);
      _baselineFile(root).writeAsStringSync(baseline);

      final run = await _gate(root, [
        '--scope',
        'changed',
        ...changeOptions(root),
      ]);

      expect(run.exitCode, 0);
      expect(
        unbroken(unframed(run.out)),
        contains(
          'Baseline: what the baseline held before the change cannot be '
          'read, so it is not known which entries the change added, and '
          'none counts as added.',
        ),
      );
    });
  });

  group('gate --scope changed, in a project in no repository,', () {
    test('does not count as added what was in the baseline when the '
        'mark was taken: growth made before that is part of '
        'the baseline mark', () async {
      final root = await _projectWithLegacy();
      _addEntryByHand(root);
      await startChange(root);

      final run = await _gate(root, _ofChange(root));

      expect(run.exitCode, 0);
      expect(run.result, containsPair('failedBecause', isEmpty));
    });

    test('does not know what the change added where the baseline file '
        'could not be read when the mark was taken: no entry '
        'counts as added, and the run says so', () async {
      final root = await _projectWithLegacy();
      final baseline = _baselineFile(root).readAsStringSync();
      _baselineFile(root).writeAsStringSync('not a baseline');
      await startChange(root);
      _baselineFile(root).writeAsStringSync(baseline);

      final run = await _gate(root, [
        '--scope',
        'changed',
        ...changeOptions(root),
      ]);

      expect(run.exitCode, 0);
      expect(
        unbroken(unframed(run.out)),
        contains(
          'Baseline: what the baseline held before the change cannot be '
          'read, so it is not known which entries the change added, and '
          'none counts as added.',
        ),
      );
      expect(
        unbroken(
          unframed(
            fullReportOf(root, '.dart_tool/assay/reports/gate-changed.txt'),
          ),
        ),
        contains('none counts as added.'),
      );
    });
  });
}
