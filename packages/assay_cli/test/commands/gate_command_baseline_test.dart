/// The command `gate` in a project with a baseline, with assay's own engine
/// for real and a standard analysis command that is recorded: the project
/// judgement honours the baseline, removes what no longer matches and
/// prints the size and the growth of the baseline; at turn end the baseline
/// does not apply to a changed file, and a change that adds entries to it
/// fails the gate. The same with the real standard analysis command is in
/// `gate_command_fixture_test.dart`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/configuration_marks.dart';
import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/standard_analysis.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';
import '../support/violations.dart';

const _session = 'abc123';

const _asJson = ['--reporter', 'json'];

const List<String> _ofSession = [
  '--scope',
  'changed',
  '--session',
  _session,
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
/// `lib/saving.dart`, and none in `lib/clean.dart`, with [files] added or
/// in place of those.
Map<String, String> _files([Map<String, String> files = const {}]) => {
  ...publishablePackage,
  'analysis_options.yaml': adoptsCore,
  'lib/old.dart': assertion,
  'lib/saving.dart': _unawaited,
  'lib/clean.dart': 'int one() => 1;\n',
  ...files,
};

/// What the standard analysis command reports in the project at [root]:
/// the violation of the SDK lint in each of [unawaitedIn] that starts with
/// [_unawaited] now. A file that was fixed, or that is gone, has none.
RecordedRuns _analysisOf(
  String root, {
  List<String> unawaitedIn = const ['lib/saving.dart'],
}) => RecordedRuns(
  stdout: reportOf([
    for (final file in unawaitedIn)
      if (File(p.joinAll([root, ...p.posix.split(file)])) case final onDisk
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

/// Runs `baseline update` in the project at [root], with `--add` when
/// [add], on the day [at], and expects that it ran.
Future<void> _updateBaseline(
  String root, {
  bool add = true,
  DateTime? at,
}) async {
  final run = await runProgram(
    root,
    ['baseline', 'update', if (add) '--add'],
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

/// Runs `gate --agent claude-code` in the project at [root], as the hook
/// at turn end does.
Future<GateRunOutcome> _hook(String root) => runGate(
  root,
  ['--agent', 'claude-code'],
  input: claudeCodeTurnEndInput(),
  setup: RunSetup(analysis: _analysisOf(root)),
);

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

/// Records in the session ledger that the agent wrote [content] to the
/// file of the project at [root] at [file], and writes it.
void _agentWrites(String root, String file, String content) {
  final path = p.joinAll([root, ...p.posix.split(file)]);
  final existedBefore = File(path).existsSync();
  writeFile(root, file, content);
  recordFileTouch(
    projectRoot: root,
    touch: FileTouch(
      session: _session,
      file: path,
      change: FileWritten(existedBefore: existedBefore),
    ),
    means: ObservationMeans(
      configurationMark: markOf(root),
      now: () => theDayOfTheGate,
      git: hermeticGit,
    ),
  );
}

/// Writes the baseline of the project at [root] with an entry more, as an
/// edit of the file or a shell command writes it, which no hook sees: the
/// entry of a violation of the blocking rule on the line [line] of
/// `lib/clean.dart`, a file that is there and that no test changes, with
/// no growth record and no stamp.
void _addEntryByHand(
  String root, {
  String line = 'int one(int? value) => value!;',
}) {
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
            lineDigest: lineDigestOf(line),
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

/// A session of an agent in a project, and how the agent changes a file
/// in it so that the gate sees the change.
typedef _Session = ({
  String root,
  void Function(String file, String content) write,
});

/// The session [_session], first observed now in a project as
/// [_projectWithLegacy] makes it, all of it committed in a throwaway
/// repository: the changed files come from git, and what the baseline was
/// before the change is its file at the session base.
Future<_Session> _inARepository({bool withBaseline = true}) async {
  final root = await _projectWithLegacy(withBaseline: withBaseline);
  ThrowawayRepository.at(root).commit();
  observe(root);
  return (
    root: root,
    write: (String file, String content) => writeFile(root, file, content),
  );
}

/// The session [_session], first observed now in a project as
/// [_projectWithLegacy] makes it, in no repository: the changed files come
/// from the session ledger, and what the baseline was before the change is
/// the baseline mark of the session.
Future<_Session> _inNoRepository({bool withBaseline = true}) async {
  final root = await _projectWithLegacy(withBaseline: withBaseline);
  observe(root);
  return (
    root: root,
    write: (String file, String content) => _agentWrites(root, file, content),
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

/// The part of a message of the gate on baseline growth of [count]
/// entries, without the entries.
String _growthHeading(int count) =>
    'Baseline growth ($count) - only a person adds entries to the baseline; '
    'remove them from the baseline file and fix the violations\n';

/// What [run], a run of the hook at turn end, printed on standard output:
/// the one JSON object a hook of Claude Code may print there.
Map<String, Object?> _answerOf(GateRunOutcome run) {
  expect(run.exitCode, 0);
  expect(LineSplitter.split(run.out), hasLength(1));
  return jsonDecode(run.out) as Map<String, Object?>;
}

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
      expect(
        messageOf(run.result).text,
        startsWith(
          'assay gate: PASS - scope: project - 0 blocking, 0 advisory, 2 in '
          'the baseline, 3 files\n',
        ),
      );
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
      expect(
        messageOf(run.result).text,
        startsWith(
          'assay gate: FAIL - scope: project - 1 blocking, 0 advisory, 2 in '
          'the baseline, 4 files\n',
        ),
      );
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
        run.out,
        contains('''
Baseline  [1 entry]
  removed in this run: 1 entry that no longer matches
  growth records:
    1  2026-11-20T12:00:00Z  2 added

ok PASS  0 blocking * 0 advisory * 0 of 3 files * 1 in the baseline
'''),
      );
      expect(
        fullReportOf(root, '.dart_tool/assay/reports/gate-project.txt'),
        contains('Baseline  [1 entry]\n'),
      );
    });

    test('leaves the known violations out of what it prints and counts '
        'them in one line, which names the full report, and lists each of '
        'them in the full report, marked', () async {
      final run = await _gate(root, const []);

      expect(run.exitCode, 0);
      expect(
        run.out,
        startsWith('''
assay gate * core * 11 rules * 3 files in the whole project

! 2 known violations  in the baseline * listed in .dart_tool/assay/reports/gate-project.txt

Baseline  [2 entries]
'''),
      );
      final report = fullReportOf(
        root,
        '.dart_tool/assay/reports/gate-project.txt',
      );
      expect(report, isNot(contains('known violation')));
      expect(
        report,
        stringContainsInOrder([
          'lib/old.dart',
          'avoid_non_null_assertion  [in the baseline]\n',
          'lib/saving.dart',
          'unawaited_futures  [in the baseline]\n',
          'ok PASS  0 blocking * 0 advisory * 2 of 3 files * 2 in the '
              'baseline\n',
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

    test('at turn end they are kept as well, and fail the gate as growth '
        'of the baseline: what was added during the run is reported, not '
        'erased', () async {
      final session = await _inARepository();
      final grown = await _baselineWithLegacy(session.root);
      session.write('lib/old.dart', assertionFixed);

      final run = await runGate(
        session.root,
        _ofSession,
        setup: _while(
          session.root,
          () => _baselineFile(session.root).writeAsStringSync(grown),
        ),
      );

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['baseline_growth']));
      expect(run.result?['baseline'], containsPair('removedNow', 1));
      expect(_entriesOf(session.root), [
        'avoid_non_null_assertion lib/legacy.dart',
        'unawaited_futures lib/saving.dart',
      ]);
      expect(_baselineOf(session.root).growth.map((record) => record.seq), [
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
      expect(
        run.out,
        contains('''
Baseline  [3 entries]
  removed in this run: none
  added since the previous commit ${adopted.substring(0, 12)}: 1 entry

Baseline growth  [1]
  growth record 2 of 2026-11-22T10:00:00.000Z, 1 entry added
    lib/new.dart: avoid_non_null_assertion

ok PASS  0 blocking * 0 advisory * 0 of 4 files * 3 in the baseline
'''),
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
        run.out,
        contains(
          '  added since the previous commit ${adopted.substring(0, 12)}: '
          'none\n',
        ),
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
      expect(console.out, contains('  added since the previous commit '));
      expect(console.out, contains(': 2 entries\n\nBaseline growth  [2]\n'));
    });

    test('the growth records of the file where the commit that is checked '
        'out has none before it', () async {
      final repository = await repositoryWithBaseline();

      final run = await _gate(repository.root, const []);

      expect(run.exitCode, 0);
      expect(
        run.out,
        contains('''
Baseline  [2 entries]
  removed in this run: none
  growth records:
    1  2026-11-20T12:00:00Z  2 added
'''),
      );
    });
  });

  for (final (place, start, before) in [
    ('a repository', _inARepository, 'its file at the session base'),
    ('no repository', _inNoRepository, 'the baseline mark of the session'),
  ]) {
    group('gate --scope changed, in a project in $place, where the '
        'baseline before the change is $before,', () {
      test('fails on a blocking violation in a changed file that the '
          'baseline knows, of either engine, and its line in the message '
          'says that it is in the baseline and blocks because its file '
          'was changed', () async {
        final session = await start();
        session
          ..write('lib/old.dart', '$assertion\nint two() => 2;\n')
          ..write('lib/saving.dart', '$_unawaited\nint three() => 3;\n');
        final before = _baselineFile(session.root).readAsStringSync();

        final run = await _gate(session.root, _ofSession);

        expect(run.err, isEmpty);
        expect(run.exitCode, 1);
        expect(
          run.result,
          containsPair('failedBecause', ['blocking_violation']),
        );
        expect(
          messageOf(run.result).text,
          allOf(
            contains(
              '  1:35 avoid_non_null_assertion [in the baseline; blocks '
              'because its file was changed]: ',
            ),
            contains(
              '  4:3 unawaited_futures [sdk] [in the baseline; blocks '
              'because its file was changed]: ',
            ),
          ),
        );
        // The baseline does not apply to a violation of a rule at turn
        // end, and the result says so of each.
        expect(_baselineOfEach(run.result), [
          'null avoid_non_null_assertion lib/old.dart',
          'null unawaited_futures lib/saving.dart',
        ]);
        expect(run.result?['summary'], containsPair('inBaseline', 2));
        expect(_baselineFile(session.root).readAsStringSync(), before);
      });

      test('fails with baseline_growth on entries that baseline update '
          '--add added, names their growth record and says what to do; '
          'once the entries are removed again it passes', () async {
        final session = await start();
        final before = _baselineFile(session.root).readAsStringSync();
        await _updateBaseline(session.root, at: theDayOfTheGate);

        final grown = await _gate(session.root, _ofSession);
        _baselineFile(session.root).writeAsStringSync(before);
        final restored = await _gate(session.root, _ofSession);

        expect(grown.exitCode, 1);
        expect(
          grown.result,
          containsPair('failedBecause', ['baseline_growth']),
        );
        expect(
          messageOf(grown.result).text,
          allOf(
            startsWith(
              'assay gate: FAIL - scope: changed files - 0 blocking, 0 '
              'advisory, 1 baseline entry added, ',
            ),
            contains(
              'Next: remove the entries added to the baseline. The gate '
              'judges again when the turn ends.\n',
            ),
            contains(
              '${_growthHeading(1)}'
              'growth record 2 of 2026-11-22T10:00:00.000Z, 1 entry added\n'
              '  lib/legacy.dart: avoid_non_null_assertion\n',
            ),
          ),
        );
        expect(restored.exitCode, 0);
        expect(restored.result, containsPair('failedBecause', isEmpty));
      });

      test('fails with baseline_growth on an entry that an edit of the '
          'baseline file added, which no hook saw and no growth record '
          'names', () async {
        final session = await start();
        _addEntryByHand(session.root);

        final run = await _gate(session.root, _ofSession);

        expect(run.exitCode, 1);
        expect(run.result, containsPair('failedBecause', ['baseline_growth']));
        expect(
          messageOf(run.result).text,
          contains(
            '${_growthHeading(1)}'
            'no growth record\n'
            '  lib/clean.dart: avoid_non_null_assertion\n',
          ),
        );
      });

      test('passes when entries were removed from the baseline file by '
          'hand: removing is never growth', () async {
        final session = await start();
        _removeEntriesByHand(session.root, 'lib/old.dart');

        final run = await _gate(session.root, _ofSession);

        expect(run.exitCode, 0);
        expect(run.result, containsPair('failedBecause', isEmpty));
        expect(_entriesOf(session.root), ['unawaited_futures lib/saving.dart']);
      });

      test('removes the entry of a violation that the change fixed, as it '
          'runs, and passes: removing by the gate is never growth, and the '
          'entries of the files it did not judge stay', () async {
        final session = await start();
        session.write('lib/old.dart', assertionFixed);

        final run = await _gate(session.root, _ofSession);
        final again = await _gate(session.root, _ofSession);

        expect(run.exitCode, 0);
        expect(run.result?['baseline'], containsPair('removedNow', 1));
        expect(run.result?['baseline'], containsPair('size', 1));
        expect(_entriesOf(session.root), ['unawaited_futures lib/saving.dart']);
        expect(again.exitCode, 0);
        expect(again.result?['baseline'], containsPair('removedNow', 0));
      });

      test('passes once the violation is fixed whose entry the change '
          'added: the gate removes the entry itself, and what it removed '
          'is not growth', () async {
        final session = await start();
        session.write('lib/new.dart', assertion);
        await _updateBaseline(session.root, at: theDayOfTheGate);
        final recorded = await _gate(session.root, _ofSession);
        session.write('lib/new.dart', assertionFixed);
        _removeEntriesByHand(session.root, 'lib/legacy.dart');

        final fixed = await _gate(session.root, _ofSession);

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
        expect(_entriesOf(session.root), [
          'avoid_non_null_assertion lib/old.dart',
          'unawaited_futures lib/saving.dart',
        ]);
      });

      test('fails with baseline_growth when the project had no baseline '
          'file and the change created one with entries', () async {
        final session = await start(withBaseline: false);
        await _updateBaseline(session.root, at: theDayOfTheGate);

        final run = await _gate(session.root, _ofSession);

        expect(run.exitCode, 1);
        expect(run.result, containsPair('failedBecause', ['baseline_growth']));
        expect(
          messageOf(run.result).text,
          contains(
            '${_growthHeading(3)}'
            'growth record 1 of 2026-11-22T10:00:00.000Z, 3 entries added\n'
            '  lib/legacy.dart: avoid_non_null_assertion\n'
            '  lib/old.dart: avoid_non_null_assertion\n'
            '  lib/saving.dart: unawaited_futures\n',
          ),
        );
      });

      test('passes when the change created a baseline file with no '
          'entry', () async {
        final session = await start(withBaseline: false);
        _baselineFile(session.root).writeAsStringSync(Baseline.empty.toText());

        final run = await _gate(session.root, _ofSession);

        expect(run.exitCode, 0);
        expect(run.result?['baseline'], containsPair('size', 0));
      });

      test('exits with 2 on a baseline file that cannot be read, and '
          'judges nothing', () async {
        final session = await start();
        session.write('lib/old.dart', '$assertion\nint two() => 2;\n');
        _baselineFile(session.root).writeAsStringSync('not a baseline');

        final run = await _gate(session.root, _ofSession);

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
    test('fails with baseline_growth on entries that the session '
        'committed: the baseline is compared with its file at the '
        'session base, before a commit and after it', () async {
      final session = await _inARepository();
      await _updateBaseline(session.root, at: theDayOfTheGate);
      ThrowawayRepository.at(session.root).commit('Record the violation');

      final run = await _gate(session.root, _ofSession);

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['baseline_growth']));
    });

    test('does not know what the change added where the baseline file at '
        'the session base cannot be read: no entry counts as added, and '
        'the run says so', () async {
      final root = await _projectWithLegacy();
      final baseline = _baselineFile(root).readAsStringSync();
      _baselineFile(root).writeAsStringSync('not a baseline');
      ThrowawayRepository.at(root).commit();
      observe(root);
      _baselineFile(root).writeAsStringSync(baseline);

      final run = await _gate(root, [
        '--scope',
        'changed',
        '--session',
        _session,
      ]);

      expect(run.exitCode, 0);
      expect(
        unbroken(run.out),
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
        'session was first observed: growth made before that is part of '
        'the baseline mark', () async {
      final root = await _projectWithLegacy();
      _addEntryByHand(root);
      observe(root);

      final run = await _gate(root, _ofSession);

      expect(run.exitCode, 0);
      expect(run.result, containsPair('failedBecause', isEmpty));
    });

    test('does not know what the change added where the baseline file '
        'could not be read when the session was first observed: no entry '
        'counts as added, and the run says so', () async {
      final root = await _projectWithLegacy();
      final baseline = _baselineFile(root).readAsStringSync();
      _baselineFile(root).writeAsStringSync('not a baseline');
      observe(root);
      _baselineFile(root).writeAsStringSync(baseline);

      final run = await _gate(root, [
        '--scope',
        'changed',
        '--session',
        _session,
      ]);

      expect(run.exitCode, 0);
      expect(
        unbroken(run.out),
        contains(
          'Baseline: what the baseline held before the change cannot be '
          'read, so it is not known which entries the change added, and '
          'none counts as added.',
        ),
      );
      expect(
        unbroken(
          fullReportOf(
            root,
            '.dart_tool/assay/reports/gate-changed-s-abc123.txt',
          ),
        ),
        contains('none counts as added.'),
      );
    });
  });

  group('the hooks of Claude Code, in a project in no repository whose '
      'baseline a shell command rewrites,', () {
    /// A project as [_projectWithLegacy] makes it, in which the hook at
    /// session start has observed the session [_session] and so taken its
    /// baseline mark, before the session did anything.
    Future<String> sessionStarted() async {
      final root = await _projectWithLegacy();
      final exitCode = await runAssay(
        ['session', 'start', '--agent', 'claude-code'],
        CommandEnvironment(
          workingDirectory: root,
          out: StringBuffer(),
          err: StringBuffer(),
          now: () => theDayOfTheGate,
          git: hermeticGit,
          readInput: () async => jsonEncode({
            'session_id': _session,
            'transcript_path': '/Users/someone/.claude/projects/p/s.jsonl',
            'cwd': root,
            'permission_mode': 'default',
            'hook_event_name': 'SessionStart',
            'source': 'startup',
            'model': 'a-model',
          }),
        ),
      );
      expect(exitCode, 0);
      return root;
    }

    test('gate --agent claude-code blocks the stop of the agent on the '
        'entry, which the session ledger never saw, with the growth in '
        'the reason', () async {
      final root = await sessionStarted();
      _addEntryByHand(root);

      final answer = _answerOf(await _hook(root));

      expect(answer, containsPair('decision', 'block'));
      expect(
        answer['reason'],
        allOf(
          startsWith(
            'assay gate: FAIL - scope: changed files - 0 blocking, 0 '
            'advisory, 1 baseline entry added, 0 changed files\n',
          ),
          contains(
            '${_growthHeading(1)}'
            'no growth record\n'
            '  lib/clean.dart: avoid_non_null_assertion\n',
          ),
        ),
      );
    });

    test('the agent is blocked once for the same growth, and released '
        'with the notice that the gate still fails when it stops again '
        'without changing anything', () async {
      final root = await sessionStarted();
      _addEntryByHand(root);

      final first = _answerOf(await _hook(root));
      final second = _answerOf(await _hook(root));
      final third = _answerOf(await _hook(root));

      expect(first, containsPair('decision', 'block'));
      for (final answer in [second, third]) {
        expect(answer.keys, ['systemMessage']);
        expect(
          answer['systemMessage'],
          startsWith(
            'assay gate: STILL FAILING - 0 blocking, 0 advisory, 1 baseline '
            'entry added, 0 changed files\n',
          ),
        );
      }
    });

    test('growth that changes blocks the agent again: another entry in '
        'place of the first, of the same rule in the same file and '
        'without a growth record like it', () async {
      final root = await sessionStarted();
      final before = _baselineFile(root).readAsStringSync();
      _addEntryByHand(root);
      final first = _answerOf(await _hook(root));
      _baselineFile(root).writeAsStringSync(before);
      _addEntryByHand(root, line: 'int two(int? value) => value!;');

      final second = _answerOf(await _hook(root));

      expect(first, containsPair('decision', 'block'));
      expect(second, containsPair('decision', 'block'));
      expect(second['reason'], contains(_growthHeading(1)));
    });

    test('the agent stops without a word once the entry is removed '
        'again', () async {
      final root = await sessionStarted();
      final before = _baselineFile(root).readAsStringSync();
      _addEntryByHand(root);
      final blocked = _answerOf(await _hook(root));
      _baselineFile(root).writeAsStringSync(before);

      final run = await _hook(root);

      expect(blocked, containsPair('decision', 'block'));
      expect(run.exitCode, 0);
      expect(run.out, isEmpty);
      expect(BlockedState.of(SessionStore(root).read(_session)), isNull);
    });
  });

  group('gate --agent claude-code, in a project in a repository,', () {
    test('releases the agent at the turn end after the one at which the '
        'gate removed entries from the baseline and failed: the baseline '
        'file the gate wrote is part of the state the agent was blocked '
        'in', () async {
      final session = await _inARepository();
      // The fix of one file lets the gate remove its entry, and the other
      // file still fails it.
      session
        ..write('lib/old.dart', assertionFixed)
        ..write('lib/saving.dart', '$_unawaited\nint three() => 3;\n');

      final first = await _hook(session.root);
      final second = await _hook(session.root);

      expect(_answerOf(first), containsPair('decision', 'block'));
      expect(_entriesOf(session.root), ['unawaited_futures lib/saving.dart']);
      expect(_answerOf(second).keys, ['systemMessage']);
    });
  });
}
