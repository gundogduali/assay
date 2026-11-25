/// The cross-file check `duplicated_code` in the gate, in the baseline and
/// on a change since a mark that holds the results of the cross-file checks
/// that stood: assay's own engine runs for real and the standard analysis
/// command is recorded. Each project is a temporary one, in a throwaway
/// repository or in none, outside the project.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/copied_code.dart';
import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/listed_change.dart';
import '../support/throwaway_repository.dart';

const _mark = '.dart_tool/assay/mark.json';

/// The result of the copy in each screen of the pair.
const _ofThePair = [
  'advisory cross_file duplicated_code lib/screens/detail.dart:4:21',
  'advisory cross_file duplicated_code lib/screens/home.dart:4:19',
];

/// A project with the function of [summaryLibrary] copied into two
/// screens, which ignores what the Dart tools keep.
Future<String> _withThePair() => projectWithCopies({
  '.gitignore': '.dart_tool/\n',
  'lib/screens/home.dart': summaryLibrary('homeSummary'),
  'lib/screens/detail.dart': summaryLibrary('detailSummary'),
});

/// The results of `duplicated_code` in [result], a result as the JSON
/// reporter writes it.
List<String> _duplicatedIn(Map<String, Object?>? result) => [
  for (final violation in violationsOf(result))
    if (violation.contains(' duplicated_code ')) violation,
];

/// Whether each result of `duplicated_code` in [result] stood in the mark,
/// by its file.
Map<String, bool> _inMarkOf(Map<String, Object?>? result) => {
  for (final violation in jsonObjects(result?['violations']))
    if (violation case {
      'rule': 'duplicated_code',
      'file': final String file,
      'inMark': final bool held,
    })
      file: held,
};

/// The entries of the baseline of the project at [root] of
/// `duplicated_code`, each by its file.
List<String> _entriesOf(String root) => [
  for (final entry in Baseline.parse(
    File(p.join(root, Baseline.fileName)).readAsStringSync(),
  ).entries)
    if (entry.rule == 'duplicated_code') entry.file,
];

/// Runs `gate` with [arguments] and the JSON reporter in the project at
/// [root], and expects it to pass.
Future<Map<String, Object?>?> _passingGate(
  String root,
  List<String> arguments,
) async {
  final run = await runGate(root, [...arguments, '--reporter', 'json']);
  expect(run.exitCode, 0, reason: run.err);
  expect(run.result?['verdict'], 'pass');
  return run.result;
}

/// Runs the program with [arguments] in the project at [root], and expects
/// it to exit with 0.
Future<void> _program(String root, List<String> arguments) async {
  final run = await runProgram(root, arguments);
  expect(run.exitCode, 0, reason: run.err);
}

void main() {
  group('duplicated_code in the judgement of the project,', () {
    test('lists the region of each copy as an advisory result of the '
        'cross-file checks, and passes', () async {
      final root = await _withThePair();

      final result = await _passingGate(root, const []);

      expect(_duplicatedIn(result), _ofThePair);
      expect(jsonObject(result?['summary'])['blocking'], 0);
    });

    test('baseline update --add records the region of each copy, and '
        'baseline update removes the entry of a region no longer '
        'found', () async {
      final root = await _withThePair();

      await _program(root, ['baseline', 'update', '--add']);
      final added = _entriesOf(root);
      writeFile(root, 'lib/screens/detail.dart', tallyLibrary);
      await _program(root, ['baseline', 'update']);

      expect(added, ['lib/screens/detail.dart', 'lib/screens/home.dart']);
      expect(_entriesOf(root), isEmpty);
    });

    test('lists a region in the baseline as known', () async {
      final root = await _withThePair();
      await _program(root, ['baseline', 'update', '--add']);

      final result = await _passingGate(root, const []);

      expect(_duplicatedIn(result), _ofThePair);
      expect(
        [
          for (final violation in jsonObjects(result?['violations']))
            if (violation['rule'] == 'duplicated_code') violation['baseline'],
        ],
        ['known', 'known'],
      );
    });
  });

  group('duplicated_code on a change since a mark that holds the results '
      'that stood, in a repository,', () {
    late ThrowawayRepository repository;

    setUp(() async {
      repository = ThrowawayRepository.at(await _withThePair())..commit();
      await _program(repository.root, ['mark', '--out', _mark, '--cross-file']);
    });

    Future<Map<String, Object?>?> ofTheChange() =>
        _passingGate(repository.root, ['--scope', 'changed', '--since', _mark]);

    test('holds the regions of the pair as in the mark, and the region of '
        'the copy the change made in a new file as not', () async {
      repository.write(
        'lib/screens/copy.dart',
        summaryLibrary('copiedSummary'),
      );

      final result = await ofTheChange();

      expect(_inMarkOf(result), {
        'lib/screens/copy.dart': false,
        'lib/screens/detail.dart': true,
        'lib/screens/home.dart': true,
      });
    });

    test('keeps the regions of the pair in the mark where the change copies '
        'the middle of the pair', () async {
      repository.write('lib/screens/tally.dart', tallyLibrary);

      final result = await ofTheChange();

      expect(_inMarkOf(result), {
        'lib/screens/detail.dart': true,
        'lib/screens/home.dart': true,
        'lib/screens/tally.dart': false,
      });
      expect(
        jsonObjects(result?['violations'])
            .where((violation) => violation['file'] == 'lib/screens/home.dart')
            .single['relatedLocations'],
        [
          for (final (file, line) in [
            ('lib/screens/detail.dart', 4),
            ('lib/screens/tally.dart', 5),
          ])
            allOf(
              containsPair('file', file),
              containsPair('range', containsPair('startLine', line)),
            ),
        ],
      );
    });
  });

  group('duplicated_code on a change since a mark that holds the results '
      'that stood, in no repository,', () {
    test('holds the regions of the pair as in the mark, and the region of '
        'the copy the change made in a new file as not', () async {
      final root = await _withThePair();
      await startChange(root, crossFile: true);
      writeFile(root, 'lib/screens/copy.dart', summaryLibrary('copiedSummary'));
      touched(root, 'lib/screens/copy.dart');

      final result = await _passingGate(root, [
        '--scope',
        'changed',
        ...changeOptions(root),
      ]);

      expect(_inMarkOf(result), {
        'lib/screens/copy.dart': false,
        'lib/screens/detail.dart': true,
        'lib/screens/home.dart': true,
      });
    });
  });
}
