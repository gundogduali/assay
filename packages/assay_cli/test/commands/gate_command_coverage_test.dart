/// `gate --coverage <file>`: the gate conditions under `assay.gate`, judged
/// by a coverage report that the project's tests wrote, in the project
/// judgement and on a change, through git and through a list of changes.
/// assay's own engine judges for real and the standard analysis command is
/// recorded. Each project is a temporary one on disk, with a report written
/// by the test and the modification times set by it; each repository is a
/// throwaway one outside the project.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/listed_change.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

/// A file of five coverable lines, by assay's own count: 1, 2, 3, 5 and 6.
const _five =
    'int f(int x) {\n'
    '  print(x);\n'
    '  return x + 1;\n'
    '}\n'
    'int g() {\n'
    '  return f(1);\n'
    '}\n';

/// Four lines that a change adds after [_five], as its lines 8 to 11.
const _more =
    'int h(int y) {\n'
    '  print(y);\n'
    '  return y * 2;\n'
    '}\n';

/// [count] lines of comments.
String _comments(int count) =>
    [for (var line = 1; line <= count; line++) '// $line\n'].join();

/// The options file that adopts the core preset and writes [conditions]
/// under `assay.gate.coverage`.
String _options(Map<String, Object> conditions) => [
  adoptsCore,
  'assay:\n  gate:\n    coverage:\n',
  for (final MapEntry(:key, :value) in conditions.entries)
    '      $key: $value\n',
].join();

/// The record of [file] in a coverage report: the lines [ran] with a hit,
/// and [notRun] without one.
String _record(
  String file, {
  List<int> ran = const [],
  List<int> notRun = const [],
}) => [
  'SF:$file\n',
  for (final line in ran) 'DA:$line,1\n',
  for (final line in notRun) 'DA:$line,0\n',
  'end_of_record\n',
].join();

/// When the files under `lib/` last changed, and when the report was
/// written: after them.
final _written = DateTime.utc(2026);
final _reported = DateTime.utc(2026, 1, 2);

const _report = 'coverage/lcov.info';

/// Writes [text] as the coverage report of the project at [root], after
/// every file under `lib/` last changed.
void _writeReport(String root, String text) {
  writeFile(root, _report, text);
  for (final file in Directory(p.join(root, 'lib')).listSync(recursive: true)) {
    if (file is File) file.setLastModifiedSync(_written);
  }
  File(p.join(root, _report)).setLastModifiedSync(_reported);
}

const List<String> _withCoverage = [
  '--coverage',
  _report,
  '--reporter',
  'json',
];

/// The conditions of [result], a result as the JSON reporter writes it.
List<Object?> _conditionsOf(Map<String, Object?>? result) =>
    jsonList(result?['conditions']);

/// The condition on the new lines with the threshold 80, of [status], with
/// [value] measured and [why].
Map<String, Object?> _onNewLines(String status, {double? value, String? why}) =>
    {
      'metric': 'coverage',
      'on': 'new_lines',
      'least': 80,
      'most': null,
      'value': value,
      'status': status,
      'why': why,
    };

/// A project in a throwaway repository that commits [_five] as
/// `lib/a.dart` and a test, under the condition on the new lines with
/// [conditions], whose change then adds [_more] to `lib/a.dart`, a new file
/// `lib/new.dart` that no test loads, and a line to the test. The report
/// says that of the three new coverable lines of `lib/a.dart` one ran.
Future<({ThrowawayRepository repository, String base})> _changedRepository(
  Map<String, Object> conditions,
) async {
  final repository = ThrowawayRepository.at(
    await temporaryProject({
      ...publishablePackage,
      'analysis_options.yaml': _options(conditions),
      'lib/a.dart': _five,
      'test/a_test.dart': 'void main() {}\n',
    }),
  );
  final base = repository.commit();
  repository
    ..write('lib/a.dart', '$_five$_more')
    ..write('lib/new.dart', _five)
    ..write('test/a_test.dart', 'void main() {\n  print(1);\n}\n');
  _writeReport(
    repository.root,
    _record('lib/a.dart', ran: [1, 2, 3, 5, 6, 8], notRun: [9, 10]) +
        _record('test/a_test.dart', ran: [1, 2]),
  );
  return (repository: repository, base: base);
}

void main() {
  group('gate --coverage, in the project judgement,', () {
    late String root;

    setUpAll(() async {
      root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': _options({'min_overall': 70}),
        'lib/a.dart': _comments(1000),
      });
    });

    test('fails on the condition on all coverable lines at 69.9 % of a '
        'threshold of 70 %, and the result matches the schema', () async {
      _writeReport(
        root,
        _record(
          'lib/a.dart',
          ran: [for (var line = 1; line <= 699; line++) line],
          notRun: [for (var line = 700; line <= 1000; line++) line],
        ),
      );

      final run = await runGate(root, _withCoverage);

      expect(run.err, isEmpty);
      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['gate_condition']));
      expect(_conditionsOf(run.result), [
        {
          'metric': 'coverage',
          'on': 'overall',
          'least': 70,
          'most': null,
          'value': 69.9,
          'status': 'failed',
          'why': null,
        },
      ]);
      final coverage = jsonObject(run.result?['coverage']);
      expect(coverage['total'], {
        'coverableLines': 1000,
        'coveredLines': 699,
        'percent': 69.9,
      });
      expect(coverage.keys, isNot(contains('newLines')));
      expect(mismatches(run.result, readResultSchema()), isEmpty);
    });

    test('passes at 70 %', () async {
      _writeReport(
        root,
        _record(
          'lib/a.dart',
          ran: [for (var line = 1; line <= 700; line++) line],
          notRun: [for (var line = 701; line <= 1000; line++) line],
        ),
      );

      final run = await runGate(root, _withCoverage);

      expect(run.exitCode, 0);
      expect(run.result, containsPair('verdict', 'pass'));
      expect(jsonObject(_conditionsOf(run.result).single)['status'], 'passed');
    });

    test('does not judge the condition where the report lists a file '
        'under lib/ that is no longer there, as after a rename, and says '
        'so', () async {
      final moved = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': _options({'min_overall': 70}),
        'lib/a.dart': _five,
        'lib/b.dart': _five,
      });
      _writeReport(
        moved,
        _record('lib/a.dart', ran: [1, 2, 3, 5, 6]) +
            _record('lib/b.dart', ran: [1, 2, 3, 5, 6]),
      );
      File(
        p.join(moved, 'lib', 'a.dart'),
      ).renameSync(p.join(moved, 'lib', 'renamed.dart'));

      final run = await runGate(moved, _withCoverage);

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(_conditionsOf(run.result), [
        {
          'metric': 'coverage',
          'on': 'overall',
          'least': 70,
          'most': null,
          'value': null,
          'status': 'not_judged',
          'why':
              'the coverage report lists lib/a.dart, which is no longer '
              'there',
        },
      ]);
      expect(jsonObject(run.result?['coverage'])['gone'], 1);
      expect(
        run.result?['notes'],
        contains(
          'Coverage: the coverage report lists 1 file of the project that is '
          'no longer there, deleted or moved since it was written: '
          'lib/a.dart. A condition that would count such a file is not '
          'judged; write the report again after the last change.',
        ),
      );
      expect(mismatches(run.result, readResultSchema()), isEmpty);
    });

    test('says in the report for a person and in the full report what the '
        'condition is short of, and what to run again', () async {
      _writeReport(
        root,
        _record(
          'lib/a.dart',
          ran: [for (var line = 1; line <= 699; line++) line],
          notRun: [for (var line = 700; line <= 1000; line++) line],
        ),
      );
      const rows = [
        'Condition         Share  Threshold  Status',
        '------------------------------------------',
        'coverage overall  69.9%  least 70%  failed',
        '',
        'Line coverage  699 of 1000 coverable lines ran (69.9%), by the report '
            'coverage/lcov.info',
      ];

      final run = await runGate(root, ['--coverage', _report]);

      expect(run.exitCode, 1);
      expect(rowsOfBox(run.out, 'Gate conditions'), rows);
      expect(
        boxesIn(
          run.out,
        ).firstWhere((box) => box.title == 'Gate conditions').right,
        '1 failed',
      );
      expect(rowsOfBox(run.out, 'x FAIL').sublist(1, 3), [
        '-> Next: raise the coverage of the project to 70% (1 more line '
            'covered), then run',
        '   `assay gate --coverage coverage/lcov.info` again.',
      ]);
      expect(
        rowsOfBox(
          fullReportOf(root, '.dart_tool/assay/reports/gate-project.txt'),
          'Gate conditions',
        ),
        rows,
      );
    });

    test('lists the condition as not judged without the option, and fails '
        'nothing by it', () async {
      final run = await runGate(root, ['--reporter', 'json']);

      expect(run.exitCode, 0);
      expect(_conditionsOf(run.result), [
        {
          'metric': 'coverage',
          'on': 'overall',
          'least': 70,
          'most': null,
          'value': null,
          'status': 'not_judged',
          'why': 'no coverage report was given (`--coverage`)',
        },
      ]);
      expect(run.result?.keys, isNot(contains('coverage')));
      expect(mismatches(run.result, readResultSchema()), isEmpty);
    });
  });

  group('gate --scope changed --base <commit> --coverage', () {
    test('counts only the new coverable lines of the changed files under '
        'lib/, all of those of a new file no test loaded as not run, and '
        'fails on the condition on them', () async {
      final (:repository, :base) = await _changedRepository({
        'min_on_new_lines': 80,
        'small_change': 0,
      });

      final run = await runGate(repository.root, [
        '--scope',
        'changed',
        '--base',
        base,
        ..._withCoverage,
      ]);

      expect(run.err, isEmpty);
      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['gate_condition']));
      expect(_conditionsOf(run.result), [_onNewLines('failed', value: 12.5)]);
      final coverage = jsonObject(run.result?['coverage']);
      expect(coverage['newLines'], {
        'coverableLines': 8,
        'coveredLines': 1,
        'percent': 12.5,
      });
      expect(
        [
          for (final file in jsonList(coverage['files']))
            if (jsonObject(file) case {
              'path': final String path,
              'newCoverableLines': final int coverable,
              'newCoveredLines': final int covered,
            })
              '$path $covered/$coverable',
        ],
        ['lib/a.dart 1/3', 'lib/new.dart 0/5'],
      );
      expect(
        run.result?['notes'],
        contains(
          'Coverage: 1 file under lib/ is not in the coverage report, as no '
          'test loaded it, and counts as not run: lib/new.dart.',
        ),
      );
      expect(mismatches(run.result, readResultSchema()), isEmpty);
    });

    test('does not judge a change of fewer new coverable lines than the '
        'small change', () async {
      final (:repository, :base) = await _changedRepository({
        'min_on_new_lines': 80,
      });

      final run = await runGate(repository.root, [
        '--scope',
        'changed',
        '--base',
        base,
        ..._withCoverage,
      ]);

      expect(run.exitCode, 0);
      expect(_conditionsOf(run.result), [
        _onNewLines(
          'not_judged',
          value: 12.5,
          why:
              'the change has 8 new coverable lines, fewer than the small '
              'change of 20',
        ),
      ]);
    });

    test('counts no new line in a file the change only moved by git, so '
        'that a move fails no condition on the new lines', () async {
      final repository = ThrowawayRepository.at(
        await temporaryProject({
          ...publishablePackage,
          'analysis_options.yaml': _options({
            'min_on_new_lines': 80,
            'small_change': 0,
          }),
          'lib/a.dart': _five,
          'lib/src/b.dart': _five,
        }),
      );
      final base = repository.commit();
      repository.git(['mv', 'lib/a.dart', 'lib/src/moved.dart']);
      _writeReport(
        repository.root,
        _record('lib/src/moved.dart', notRun: [1, 2, 3, 5, 6]) +
            _record('lib/src/b.dart', notRun: [1, 2, 3, 5, 6]),
      );

      final run = await runGate(repository.root, [
        '--scope',
        'changed',
        '--base',
        base,
        ..._withCoverage,
      ]);

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(_conditionsOf(run.result), [
        _onNewLines('not_judged', why: 'the change has no new coverable line'),
      ]);
    });

    test('does not judge the new lines where the report is older than a '
        'changed file, and names it', () async {
      final (:repository, :base) = await _changedRepository({
        'min_on_new_lines': 80,
        'small_change': 0,
      });
      File(
        p.join(repository.root, 'lib', 'a.dart'),
      ).setLastModifiedSync(_reported.add(const Duration(hours: 1)));

      final run = await runGate(repository.root, [
        '--scope',
        'changed',
        '--base',
        base,
        ..._withCoverage,
      ]);

      expect(run.exitCode, 0);
      expect(_conditionsOf(run.result), [
        _onNewLines(
          'not_judged',
          why: 'the coverage report is older than lib/a.dart',
        ),
      ]);
      expect(
        run.result?['notes'],
        contains(
          startsWith(
            'Coverage: the coverage report is older than 1 '
            'file under lib/, changed since it was written: lib/a.dart.',
          ),
        ),
      );
    });
  });

  group('gate --scope changed --since <mark> --changes <file> --coverage', () {
    test('counts the new lines against the before-state the list of '
        'changes carries, in a project in no repository', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': _options({
          'min_on_new_lines': 80,
          'small_change': 0,
        }),
        'lib/a.dart': _five,
      });
      await startChange(root);
      writeFile(root, 'lib/a.dart', '$_five$_more');
      touched(root, 'lib/a.dart');
      writeFile(root, 'lib/new.dart', _five);
      touched(root, 'lib/new.dart');
      _writeReport(root, _record('lib/a.dart', ran: [1, 2, 3, 5, 6, 8, 9, 10]));

      final run = await runGate(root, [
        '--scope',
        'changed',
        ...changeOptions(root),
        ..._withCoverage,
      ]);

      expect(run.err, isEmpty);
      expect(run.exitCode, 1);
      expect(_conditionsOf(run.result), [_onNewLines('failed', value: 37.5)]);
      expect(mismatches(run.result, readResultSchema()), isEmpty);
    });

    test('lists the conditions as not judged without the option, as the '
        'gate at turn end runs, and gives the verdict it gave '
        'before', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': _options({
          'min_on_new_lines': 80,
          'min_overall': 70,
        }),
        'lib/a.dart': _five,
      });
      await startChange(root);
      writeFile(root, 'lib/a.dart', '$_five$assertion');
      touched(root, 'lib/a.dart');

      final run = await runGate(root, [
        '--scope',
        'changed',
        ...changeOptions(root),
        '--reporter',
        'json',
      ]);

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['blocking_violation']));
      expect(
        [
          for (final condition in _conditionsOf(run.result))
            '${jsonObject(condition)['on']} ${jsonObject(condition)['status']}',
        ],
        ['new_lines not_judged', 'overall not_judged'],
      );
      expect(run.result?.keys, isNot(contains('coverage')));
    });
  });

  group('gate --coverage with a report it cannot judge by', () {
    late String root;

    setUpAll(() async {
      root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': _options({'min_overall': 70}),
        'lib/a.dart': _five,
      });
      writeFile(root, 'coverage/other.info', _record('/elsewhere/lib/a.dart'));
      // As `format_coverage --lcov -b lib` writes it, every line run.
      writeFile(
        root,
        'coverage/from_lib.info',
        _record('a.dart', ran: [1, 2, 3, 5, 6]),
      );
    });

    test('is a usage error that writes no result, for a report that is not '
        'there or names no file of the project', () async {
      for (final (report, said) in [
        (
          'coverage/missing.info',
          'assay could not read the coverage report at '
              '`coverage/missing.info`',
        ),
        ('coverage/other.info', 'names no file of the project'),
        ('coverage/from_lib.info', 'names no file of the project'),
      ]) {
        final run = await runGate(root, [
          '--coverage',
          report,
          '--reporter',
          'json',
        ]);

        expect(run.exitCode, 2, reason: report);
        expect(run.err, contains(said));
        expect(run.out, isEmpty);
      }
    });

    test('reads no report under a configuration error, which is the '
        'answer', () async {
      final broken = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': '$adoptsCore\nassay:\n  gate:\n    x: 1\n',
        'lib/a.dart': _five,
      });

      final run = await runGate(broken, [
        '--coverage',
        'coverage/missing.info',
        '--reporter',
        'json',
      ]);

      expect(run.exitCode, 2);
      expect(
        run.result,
        containsPair('failedBecause', ['configuration_error']),
      );
      expect(_conditionsOf(run.result), isEmpty);
      expect(run.result?.keys, isNot(contains('coverage')));
    });
  });
}
