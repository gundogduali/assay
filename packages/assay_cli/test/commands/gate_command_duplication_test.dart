/// `gate --duplication`: the gate conditions under `assay.gate.duplication`,
/// judged by the duplicated code that the cross-file check
/// `duplicated_code` finds, in the project judgement and on a change,
/// through git and through a list of changes, and listed as not judged
/// without the flag, as at the turn end of an agent. assay's own engine
/// judges for real and the standard analysis command is recorded. Each
/// project is a temporary one on disk; each repository is a throwaway one
/// outside the project.
library;

import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/copied_code.dart';
import '../support/gate_runs.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/listed_change.dart';
import '../support/throwaway_repository.dart';

const _mark = '.dart_tool/assay/mark.json';

/// The options after the include of the preset that write [conditions]
/// under `assay.gate.duplication` and [more] after them.
String _options(Map<String, Object> conditions, {String more = ''}) => [
  'assay:\n  gate:\n    duplication:\n',
  for (final MapEntry(:key, :value) in conditions.entries)
    '      $key: $value\n',
  more,
].join();

/// A library of [count] code lines, none of which any other file copies.
String _distinct(int count) => [
  for (var line = 1; line <= count; line++) "const filler$line = '$line';\n",
].join();

/// The files of a project in which the function of [summaryLibrary] is
/// copied into two screens: 58 of the 71 code lines the check reads are
/// duplicated, 29 of the 30 of each screen; and [more] besides.
Map<String, String> _pair([Map<String, String> more = const {}]) => {
  '.gitignore': '.dart_tool/\n',
  'lib/screens/home.dart': summaryLibrary('homeSummary'),
  'lib/screens/detail.dart': summaryLibrary('detailSummary'),
  ...more,
};

/// The condition of [result] on [on], a result as the JSON reporter writes
/// it, with its least and its most.
Map<String, Object?> _condition(Map<String, Object?>? result, String on) =>
    jsonObjects(result?['conditions']).singleWhere(
      (condition) =>
          condition['metric'] == 'duplication' && condition['on'] == on,
    );

/// The status of the condition of [result] on [on], with its value and
/// why it was not judged.
List<Object?> _shown(Map<String, Object?>? result, String on) {
  final condition = _condition(result, on);
  return [condition['status'], condition['value'], condition['why']];
}

/// Runs `gate` with [arguments] and the JSON reporter in the project at
/// [root], and expects a result that the result schema describes.
Future<GateRunOutcome> _gate(String root, List<String> arguments) async {
  final run = await runGate(root, [...arguments, '--reporter', 'json']);
  expect(run.result, isNotNull, reason: run.err);
  expect(mismatches(run.result, readResultSchema()), isEmpty);
  return run;
}

/// Runs the program with [arguments] in the project at [root], and expects
/// it to exit with 0.
Future<void> _program(String root, List<String> arguments) async {
  final run = await runProgram(root, arguments);
  expect(run.exitCode, 0, reason: run.err);
}

const _notAsked =
    'the gate was not asked to judge duplication (`--duplication`)';

void main() {
  group('gate --duplication, in the project judgement,', () {
    // 58 duplicated lines: of 1150 code lines 5.04%, shown 5.1%, of 1160
    // exactly 5.0%.
    Future<String> withShareOf(int codeLines) => projectWithCopies(
      _pair({'lib/filler.dart': _distinct(codeLines - 71)}),
      options: _options({'max_overall': 5}),
    );

    test('fails just above a ceiling of 5 %, shown as 5.1 %, with '
        'gate_condition, and shows the duplicated code of every file the '
        'check read', () async {
      final root = await withShareOf(1150);

      final run = await _gate(root, ['--duplication']);

      expect(run.exitCode, 1);
      expect(run.result?['failedBecause'], ['gate_condition']);
      expect(_shown(run.result, 'overall'), ['failed', 5.1, null]);
      expect(_condition(run.result, 'overall'), containsPair('most', 5));
      expect(jsonObject(run.result?['duplication'])['total'], {
        'codeLines': 1150,
        'duplicatedLines': 58,
        'percent': 5.1,
      });
    });

    test('passes at exactly 5 %, by the counts', () async {
      final root = await withShareOf(1160);

      final run = await _gate(root, ['--duplication']);

      expect(run.exitCode, 0, reason: run.out);
      expect(_shown(run.result, 'overall'), ['passed', 5.0, null]);
    });

    test('lists the condition as not judged without the flag, measures '
        'nothing and passes', () async {
      final root = await withShareOf(1150);

      final run = await _gate(root, const []);

      expect(run.exitCode, 0, reason: run.out);
      expect(_shown(run.result, 'overall'), ['not_judged', null, _notAsked]);
      expect(run.result?.keys, isNot(contains('duplication')));
    });

    test('says how far to lower the duplication, and repeats the flag in '
        'the command to run again', () async {
      final root = await withShareOf(1150);

      final run = await runGate(root, ['--duplication']);

      expect(run.exitCode, 1);
      expect(
        unbroken(unframed(run.out)),
        allOf(
          contains(
            'Duplication 58 of 1150 code lines duplicated (5.1%), in blocks '
            'of at least 100 tokens and 10 lines',
          ),
          contains(
            'Next: lower the duplication of the project to 5% (1 fewer '
            'duplicated line), then run `assay gate --duplication` again.',
          ),
        ),
      );
    });

    test('judges nothing where the check is switched off, and says '
        'so', () async {
      final root = await projectWithCopies(
        _pair(),
        options: _options(
          {'max_overall': 5},
          more:
              '  cross_file:\n'
              '    duplicated_code:\n'
              '      enabled: false\n',
        ),
      );

      final run = await _gate(root, ['--duplication']);

      expect(run.exitCode, 0, reason: run.out);
      expect(_shown(run.result, 'overall'), [
        'not_judged',
        null,
        'the check `duplicated_code` is switched off',
      ]);
      expect(run.result?.keys, isNot(contains('duplication')));
      expect(
        jsonList(run.result?['notes']),
        contains(startsWith('Duplication: the check `duplicated_code` is')),
      );
    });
  });

  group('gate --duplication on a change in a repository', () {
    late ThrowawayRepository repository;
    late String base;

    setUp(() async {
      repository = ThrowawayRepository.at(
        await projectWithCopies(
          _pair(),
          options: _options({'max_on_new_lines': 3, 'max_overall': 90}),
        ),
      );
      base = repository.commit();
    });

    Future<GateRunOutcome> ofTheChange({bool asked = true}) => _gate(
      repository.root,
      ['--scope', 'changed', '--base', base, if (asked) '--duplication'],
    );

    test('counts only the new code lines of the changed files the check '
        'reads, and fails on them', () async {
      repository
        ..write('lib/screens/copy.dart', summaryLibrary('copiedSummary'))
        ..write('test/copy_test.dart', summaryLibrary('testedSummary'));

      final run = await ofTheChange();
      final duplication = jsonObject(run.result?['duplication']);

      expect(run.exitCode, 1);
      expect(run.result?['failedBecause'], ['gate_condition']);
      expect(duplication['newLines'], {
        'codeLines': 30,
        'duplicatedLines': 29,
        'percent': 96.7,
      });
      expect(
        [
          for (final file in jsonObjects(duplication['files']))
            if (file.containsKey('newCodeLines')) file['path'],
        ],
        ['lib/screens/copy.dart'],
      );
      expect(_shown(run.result, 'new_lines'), ['failed', 96.7, null]);
      expect(_shown(run.result, 'overall'), ['passed', 86.2, null]);
    });

    test('does not judge a change of 19 new code lines, the small change '
        'less one, and judges one of 20', () async {
      repository.write('lib/small.dart', _distinct(19));
      final small = await ofTheChange();
      repository.write('lib/small.dart', _distinct(20));
      final judged = await ofTheChange();

      expect(_shown(small.result, 'new_lines'), [
        'not_judged',
        0.0,
        'the change has 19 new code lines, fewer than the small change of 20',
      ]);
      expect(_shown(judged.result, 'new_lines'), ['passed', 0.0, null]);
    });

    test('counts no new line in a file that git only moved', () async {
      repository.git([
        'mv',
        'lib/screens/detail.dart',
        'lib/screens/moved.dart',
      ]);

      final run = await ofTheChange();

      expect(
        jsonObject(jsonObject(run.result?['duplication'])['newLines']),
        containsPair('codeLines', 0),
      );
      expect(_shown(run.result, 'new_lines'), [
        'not_judged',
        null,
        'the change has no new code line',
      ]);
    });

    test('without the flag, lists each condition as not judged and decides '
        'as it did, by the same violations', () async {
      repository.write(
        'lib/screens/copy.dart',
        summaryLibrary('copiedSummary'),
      );

      final run = await ofTheChange(asked: false);

      expect(run.exitCode, 0, reason: run.out);
      expect(run.result?['failedBecause'], isEmpty);
      expect(_shown(run.result, 'new_lines'), ['not_judged', null, _notAsked]);
      expect(_shown(run.result, 'overall'), ['not_judged', null, _notAsked]);
      expect(run.result?.keys, isNot(contains('duplication')));
    });
  });

  group('the turn end of an agent, gate --scope changed --since a mark,', () {
    late ThrowawayRepository repository;

    setUp(() async {
      repository = ThrowawayRepository.at(
        await projectWithCopies(
          _pair(),
          options: _options({'max_on_new_lines': 3, 'max_overall': 5}),
        ),
      )..commit();
      await _program(repository.root, ['mark', '--out', _mark]);
      repository.write('README.md', '# A project\n');
    });

    Future<GateRunOutcome> atTurnEnd(List<String> more) => _gate(
      repository.root,
      ['--scope', 'changed', '--since', _mark, ...more],
    );

    test('judges no condition on duplication and runs no cross-file pass '
        'for a change that holds no Dart file, and passes', () async {
      final run = await atTurnEnd(const []);

      expect(run.exitCode, 0, reason: run.out);
      expect(run.result?['crossFilePass'], 'not_run');
      expect(_shown(run.result, 'overall'), ['not_judged', null, _notAsked]);
    });

    test('runs the pass for the conditions with the flag, whatever the '
        'change holds, and fails on the duplication of the project', () async {
      final run = await atTurnEnd(const ['--duplication']);

      expect(run.exitCode, 1);
      expect(run.result?['crossFilePass'], 'ran');
      expect(_shown(run.result, 'overall'), ['failed', 81.7, null]);
      expect(_shown(run.result, 'new_lines'), [
        'not_judged',
        null,
        'the change has no new code line',
      ]);
      expect(
        jsonList(run.result?['notes']),
        isNot(contains(startsWith('Cross-file checks: not run'))),
      );
    });
  });

  group('gate --duplication on a change that holds no file the cross-file '
      'checks read, with duplicated_code switched off,', () {
    late ThrowawayRepository repository;
    late String base;

    setUp(() async {
      repository = ThrowawayRepository.at(
        await projectWithCopies(
          _pair({'lib/src/unused.dart': 'const unused = 1;\n'}),
          options: _options(
            {'max_on_new_lines': 3, 'max_overall': 5},
            more:
                '  cross_file:\n'
                '    duplicated_code:\n'
                '      enabled: false\n',
          ),
        ),
      );
      base = repository.commit();
      repository.write('README.md', '# A project\n');
    });

    test('runs no cross-file pass, lists no result of the other checks and '
        'says why they did not run, as without the flag', () async {
      final run = await _gate(repository.root, [
        '--scope',
        'changed',
        '--base',
        base,
        '--duplication',
      ]);

      expect(run.exitCode, 0, reason: run.out);
      expect(run.result?['crossFilePass'], 'not_run');
      for (final on in ['overall', 'new_lines']) {
        expect(_shown(run.result, on), [
          'not_judged',
          null,
          'the check `duplicated_code` is switched off',
        ]);
      }
      expect(violationsOf(run.result), isEmpty);
      expect(
        jsonList(run.result?['notes']),
        contains(startsWith('Cross-file checks: not run')),
      );
    });
  });

  group('gate --duplication on a change in no repository, by a list of '
      'changes,', () {
    test('counts the new code lines of a copy the change made', () async {
      final root = await projectWithCopies(
        _pair(),
        options: _options({'max_on_new_lines': 3}),
      );
      await startChange(root);
      writeFile(root, 'lib/screens/copy.dart', summaryLibrary('copied'));
      touched(root, 'lib/screens/copy.dart');

      final run = await _gate(root, [
        '--scope',
        'changed',
        ...changeOptions(root),
        '--duplication',
      ]);

      expect(run.exitCode, 1);
      expect(_shown(run.result, 'new_lines'), ['failed', 96.7, null]);
    });
  });
}
