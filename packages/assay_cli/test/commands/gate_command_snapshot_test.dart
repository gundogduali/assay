/// `gate --snapshot <file or directory>`: the record of the project
/// judgement, written once the reports are, against what the JSON result
/// of the same run says. assay's own engine judges for real and the
/// standard analysis command is recorded; each project is a temporary one
/// on disk, each repository a throwaway one outside the project.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/snapshot/snapshot_of_result.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/copied_code.dart';
import '../support/gate_runs.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

/// The moment of the runs, with a part of a second that the record leaves
/// out.
final _now = DateTime.utc(2026, 11, 26, 10, 0, 0, 250);

const _report = 'coverage/lcov.info';

/// A function with a violation of the blocking rule
/// `avoid_non_null_assertion`, and one beside it whose violation a
/// suppression hides.
const _suppressed =
    'int widthOf(String? text) => text!.length;\n'
    '\n'
    '// The text is never null here: the caller checks it.\n'
    '// ignore: assay/avoid_non_null_assertion\n'
    'int heightOf(String? text) => text!.length;\n';

/// Runs `baseline update --add` in the project at [root] at [at], and
/// expects that it ran.
Future<void> _addToTheBaseline(String root, DateTime at) async {
  final run = await runProgram(root, [
    'baseline',
    'update',
    '--add',
  ], setup: RunSetup(now: at));
  expect(run.exitCode, 0, reason: run.err);
}

/// A project in a throwaway repository on the branch `main`, under the
/// strict preset with a condition on coverage and one on duplication. Its
/// first commit holds a violation in `lib/old.dart` and two screens that
/// copy one function, with the baseline of all their violations; its
/// second commit adds a violation in `lib/sized.dart` to the baseline, and
/// a file with a violation the baseline does not hold and a suppression.
/// A coverage report says that the first line of each screen ran.
Future<ThrowawayRepository> _twoCommits() async {
  final repository = ThrowawayRepository.at(
    await projectWithCopies(
      {
        '.gitignore': '.dart_tool/\n',
        'lib/screens/home.dart': summaryLibrary('homeSummary'),
        'lib/screens/detail.dart': summaryLibrary('detailSummary'),
        'lib/old.dart': assertion,
      },
      options:
          'assay:\n  gate:\n'
          '    coverage:\n      min_overall: 50\n'
          '    duplication:\n      max_overall: 5\n',
    ),
  );
  await _addToTheBaseline(repository.root, DateTime.utc(2026, 11, 20));
  repository
    ..commit('Adopt assay')
    ..write('lib/sized.dart', 'int sizeOf(List<int>? all) => all!.length;\n');
  await _addToTheBaseline(repository.root, DateTime.utc(2026, 11, 24));
  return repository
    ..write('lib/fresh.dart', _suppressed)
    ..commit('Measure the text')
    ..write(
      _report,
      [
        for (final screen in ['home', 'detail'])
          'SF:lib/screens/$screen.dart\nDA:4,1\nDA:5,0\nend_of_record\n',
      ].join(),
    );
}

/// The one record that the directory [directory] holds, with its name.
({String name, Map<String, Object?> record}) _recordIn(String directory) {
  final file = Directory(directory).listSync().single as File;
  final lines = const LineSplitter().convert(file.readAsStringSync());
  return (
    name: p.basename(file.path),
    record: jsonObject(jsonDecode(lines.single)),
  );
}

/// The record of the file at [path].
Map<String, Object?> _recordAt(String path) =>
    jsonObject(jsonDecode(File(path).readAsStringSync()));

/// The violations of [result], a result as the JSON reporter writes it,
/// counted as a record counts them: by tier, and by rule in the order of
/// the names, each new or known as the result says.
Map<String, Object?> _countedIn(Map<String, Object?> result) {
  final byRule = <String, Map<String, Object?>>{};
  final byTier = {
    for (final tier in ['blocking', 'advisory']) tier: {'new': 0, 'known': 0},
  };
  for (final violation in jsonObjects(result['violations'])) {
    final state = violation['baseline'] == 'known' ? 'known' : 'new';
    final tier = jsonText(violation['tier']);
    final rule = byRule.putIfAbsent(
      jsonText(violation['rule']),
      () => {
        'rule': violation['rule'],
        'source': violation['source'],
        'tier': tier,
        'new': 0,
        'known': 0,
      },
    );
    rule[state] = jsonInt(rule[state]) + 1;
    byTier[tier]?[state] = (byTier[tier]?[state] ?? 0) + 1;
  }
  return {
    ...byTier,
    'byRule': [for (final rule in byRule.keys.toList()..sort()) byRule[rule]],
    'suppressions': jsonList(result['suppressions']).length,
  };
}

/// The conditions of [result], a result as the JSON reporter writes it, as
/// a record holds them.
List<Map<String, Object?>> _conditionsIn(Map<String, Object?> result) => [
  for (final condition in jsonObjects(result['conditions']))
    {
      'metric': condition['metric'],
      'on': condition['on'],
      'bound': condition['least'] == null ? 'most' : 'least',
      'threshold': condition['least'] ?? condition['most'],
      'value': condition['value'],
      'status': condition['status'],
    },
];

void main() {
  group('gate --snapshot, in a repository with two commits on main,', () {
    late ThrowawayRepository repository;
    late GateRunOutcome run;
    late String name;
    late Map<String, Object?> record;

    setUpAll(() async {
      repository = await _twoCommits();
      run = await runGate(repository.root, [
        '--snapshot',
        'snapshots/',
        '--reporter',
        'json',
        '--coverage',
        _report,
        '--duplication',
      ], setup: RunSetup(now: _now));
      (:name, :record) = _recordIn(p.join(repository.root, 'snapshots'));
    });

    test('writes one line, named by the moment, the commit and the '
        'command, that matches the description of the record', () {
      expect(run.exitCode, 1, reason: run.err);
      expect(
        name,
        '20261126T100000Z-${repository.currentCommit.substring(0, 12)}-'
        'gate.json',
      );
      expect(mismatches(record, readSnapshotSchema()), isEmpty);
    });

    test('holds the moment of the run, the commit with its time and its '
        'branch, the versions, the package and the configuration', () {
      final committedAt = DateTime.parse(
        repository.git(['show', '-s', '--format=%cI', 'HEAD']),
      ).toUtc();

      expect(record, containsPair('at', '2026-11-26T10:00:00Z'));
      expect(record['commit'], {
        'id': repository.currentCommit,
        'committedAt': '${committedAt.toIso8601String().substring(0, 19)}Z',
        'branch': 'main',
      });
      expect(record['versions'], {
        'assay': assayVersion,
        'assayLints': assayVersion,
      });
      expect(record, containsPair('package', 'temporary_project'));
      expect(record['configuration'], {
        'preset': 'strict',
        'rulesOn': ruleRegistry.rules.length,
        'rules': rulesDigestOf([
          for (final rule in ruleRegistry.rules) rule.name,
        ]),
        'errors': 0,
      });
    });

    test('holds the files, the verdict, the conditions and the shares that '
        'the JSON result says', () {
      final result = run.result ?? const {};
      final summary = jsonObject(result['summary']);

      expect(record['files'], {
        'judged': summary['filesJudged'],
        'notJudged': summary['filesNotJudged'],
      });
      expect(record['gate'], {
        'verdict': result['verdict'],
        'failedBecause': result['failedBecause'],
        'conditions': _conditionsIn(result),
      });
      expect(_conditionsIn(result), hasLength(2));
      expect(record['coverage'], jsonObject(result['coverage'])['total']);
      expect(record['duplication'], jsonObject(result['duplication'])['total']);
    });

    test('holds the violations by tier and by rule, new and known, the '
        'suppressions and the baseline that the JSON result says', () {
      final result = run.result ?? const {};
      final baseline = jsonObject(result['baseline']);
      final violations = jsonObject(record['violations']);

      expect(violations, _countedIn(result));
      expect(jsonObject(violations['blocking']), {'new': 1, 'known': 2});
      expect(violations['suppressions'], 1);
      expect(record['baseline'], {
        'size': baseline['size'],
        'growthRecords': 2,
        'addedSincePreviousCommit': jsonList(
          jsonObject(result['baselineGrowth'])['entries'],
        ).length,
      });
      expect(
        jsonObject(record['baseline'])['addedSincePreviousCommit'],
        greaterThan(0),
      );
    });
  });

  group('gate --snapshot <file>', () {
    test('records no branch at a detached HEAD', () async {
      final repository =
          ThrowawayRepository.at(
              await temporaryProject({
                ...publishablePackage,
                'analysis_options.yaml': adoptsCore,
                'lib/a.dart': assertionFixed,
              }),
            )
            ..commit()
            ..git(['checkout', '--quiet', '--detach']);

      final run = await runGate(repository.root, ['--snapshot', 'record.json']);

      expect(run.exitCode, 0, reason: run.err);
      final record = _recordAt(p.join(repository.root, 'record.json'));
      expect(jsonObject(record['commit'])['id'], repository.currentCommit);
      expect(jsonObject(record['commit'])['branch'], isNull);
    });

    test(
      'records no commit for a project in no repository, and under a '
      'configuration error the errors, the verdict and no counted part',
      () async {
        final root = await temporaryProject({
          ...publishablePackage,
          'analysis_options.yaml':
              '${adoptsCore}assay:\n  rules:\n    avoid_dynamic:\n      max: 3\n',
          'lib/a.dart': assertion,
        });

        final run = await runGate(root, [
          '--snapshot',
          'snapshots/',
        ], setup: RunSetup(now: _now));

        expect(run.exitCode, 2);
        final (:name, :record) = _recordIn(p.join(root, 'snapshots'));
        expect(name, '20261126T100000Z-no-commit-gate.json');
        expect(record['commit'], isNull);
        expect(jsonObject(record['configuration'])['errors'], 1);
        expect(record['gate'], {
          'verdict': 'fail',
          'failedBecause': ['configuration_error'],
          'conditions': <Object?>[],
        });
        expect(record.keys, isNot(contains('files')));
        expect(record.keys, isNot(contains('violations')));
        expect(mismatches(record, readSnapshotSchema()), isEmpty);
      },
    );

    test('that cannot be written ends the gate with 3, after the other '
        'reports are written and with the verdict shown', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': adoptsCore,
        'lib/a.dart': assertion,
        'blocked': 'a file, where a directory would have to be\n',
      });

      final run = await runGate(root, [
        '--snapshot',
        'blocked/record.json',
        '--reporter',
        'json:result.json',
      ]);

      expect(run.exitCode, 3);
      expect(
        run.err,
        contains('assay could not write the snapshot to `blocked/record.json`'),
      );
      expect(run.err, contains('FAIL'));
      expect(_recordAt(p.join(root, 'result.json'))['command'], 'gate');
      expect(File(p.join(root, 'blocked')).existsSync(), isTrue);
    });

    test('is a usage error on a change: a snapshot records the whole '
        'project', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': adoptsCore,
      });

      final run = await runGate(root, [
        '--scope',
        'changed',
        '--snapshot',
        'record.json',
      ]);

      expect(run.exitCode, 2);
      expect(run.err, contains('a snapshot records the whole project'));
      expect(File(p.join(root, 'record.json')).existsSync(), isFalse);
    });
  });
}
