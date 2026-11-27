import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/baseline_project.dart';
import '../support/console_text.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/test_rules.dart';

/// A line that violates the blocking rule and is in no baseline.
const _thirdAssertion = 'int third(int? value) => value!;\n';

/// The blocking rule of the baseline project, which does what [meanwhile]
/// says each time it judges a file: what another program does to the
/// project while `check` judges.
final class _JudgesWhile extends Rule {
  const _JudgesWhile(this.meanwhile);

  /// What happens while the rule judges.
  final void Function() meanwhile;

  static const _rule = AvoidNonNullAssertion();

  @override
  String get name => _rule.name;

  @override
  Tier get tier => _rule.tier;

  @override
  RuleScope get scope => _rule.scope;

  @override
  String get message => _rule.message;

  @override
  String get howToFix => _rule.howToFix;

  @override
  RuleParameterSchema get parameterSchema => _rule.parameterSchema;

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    meanwhile();
    return _rule.violationsIn(unit, parameters);
  }
}

/// What `check --reporter json` wrote in [project], decoded, with the exit
/// code of the run.
Future<({int exitCode, Map<String, Object?> result})> _checkedAsJson(
  String project, [
  List<String> arguments = const [],
]) async {
  final run = await runIn(project, [
    'check',
    '--reporter',
    'json',
    ...arguments,
  ]);
  return (
    exitCode: run.exitCode,
    result: jsonDecode(run.out) as Map<String, Object?>,
  );
}

/// What a result says of each of its violations: the line it starts on and
/// what the baseline holds of it.
List<(Object?, Object?)> _violationsOf(Map<String, Object?> result) => [
  for (final violation in jsonList(
    result['violations'],
  ).cast<Map<String, Object?>>())
    (jsonObject(violation['range'])['startLine'], violation['baseline']),
];

void main() {
  late String project;

  // The baseline is created by the command that creates it, on a project
  // with two blocking violations and an advisory one.
  setUp(() async {
    project = await baselineProject();
    await runIn(project, ['baseline', 'update', '--add']);
  });

  group('check, in a project whose baseline holds every violation,', () {
    test('passes, lists no violation and counts those the baseline '
        'holds, in a row that names the command that lists them', () async {
      final run = await runIn(project, ['check']);

      expect(run.exitCode, 0);
      expect(titlesIn(run.out), ['assay check', 'ok PASS']);
      expect(rowsOfBox(run.out, 'ok PASS'), [
        '0 blocking * 0 advisory * 0 of 2 files * 3 in the baseline',
        '! 3 known violations  in the baseline * listed by '
            '`assay check --no-baseline`',
      ]);
      expect(run.err, isEmpty);
    });

    test('writes a result in which every violation is known, the count of '
        'them, and the state of the baseline', () async {
      final (:exitCode, :result) = await _checkedAsJson(project);

      expect(exitCode, 0);
      expect(result['verdict'], 'pass');
      expect(_violationsOf(result), [(1, 'known'), (2, 'known'), (3, 'known')]);
      expect(result['summary'], containsPair('inBaseline', 3));
      expect(result['summary'], containsPair('blocking', 2));
      expect(result['baseline'], {
        'file': 'assay_baseline.json',
        'size': 3,
        'removedNow': 0,
        'growth': [
          {'seq': 1, 'at': '2026-11-20T12:00:00Z', 'added': 3},
        ],
      });
      expect(mismatches(result, readResultSchema()), isEmpty);
    });

    test('leaves the baseline file as it is', () async {
      final before = baselineFileOf(project).readAsStringSync();
      final writtenAt = baselineFileOf(project).lastModifiedSync();

      await runIn(project, ['check']);

      expect(baselineFileOf(project).readAsStringSync(), before);
      expect(baselineFileOf(project).lastModifiedSync(), writtenAt);
    });
  });

  group('check, against a baseline,', () {
    test('fails on a blocking violation the baseline does not hold, and '
        'lists that one alone', () async {
      writeIn(
        project,
        'lib/old.dart',
        '$firstAssertion$secondAssertion$namedFunction$_thirdAssertion',
      );

      final run = await runIn(project, ['check']);

      expect(run.exitCode, 1);
      expect(rowsOfBox(run.out, 'Violations').skip(2), [
        'lib/old.dart  1 violation',
        'x  4:31  avoid_non_null_assertion  blocking',
      ]);
      expect(rowsOfBox(run.out, 'x FAIL'), [
        '1 blocking * 0 advisory * 1 of 2 files * 3 in the baseline',
        '! 3 known violations  in the baseline * listed by '
            '`assay check --no-baseline`',
        '-> Next: fix the blocking violations, then run `assay check` again.',
      ]);
    });

    test('says of each violation whether it is known or new, and adds '
        'nothing to the baseline', () async {
      writeIn(
        project,
        'lib/old.dart',
        '$firstAssertion$secondAssertion$namedFunction$_thirdAssertion',
      );
      final before = baselineFileOf(project).readAsStringSync();

      final (:exitCode, :result) = await _checkedAsJson(project);

      expect(exitCode, 1);
      expect(result['failedBecause'], ['blocking_violation']);
      expect(_violationsOf(result), [
        (1, 'known'),
        (2, 'known'),
        (3, 'known'),
        (4, 'new'),
      ]);
      expect(baselineFileOf(project).readAsStringSync(), before);
    });

    test('removes the entry of a violation that was fixed, and says '
        'so', () async {
      writeIn(project, 'lib/old.dart', '$firstAssertion$namedFunction');

      final run = await runIn(project, ['check']);

      expect(run.exitCode, 0);
      expect(titlesIn(run.out), ['assay check', 'ok PASS']);
      expect(rowsOfBox(run.out, 'ok PASS'), [
        '0 blocking * 0 advisory * 0 of 2 files * 2 in the baseline',
        '! 2 known violations  in the baseline * listed by '
            '`assay check --no-baseline`',
        'Removed 1 entry that no longer matches from assay_baseline.json.',
      ]);
      expect(baselineOf(project).entries, {
        entryFor('avoid_non_null_assertion', firstAssertion),
        entryFor('report_named_functions', namedFunction),
      });
      expect(baselineOf(project).growth.single.added, 3);
    });

    test('names the entries it removed in its result, and the size that '
        'is left', () async {
      writeIn(project, 'lib/old.dart', firstAssertion);

      final (:exitCode, :result) = await _checkedAsJson(project);

      expect(exitCode, 0);
      expect(result['baseline'], containsPair('removedNow', 2));
      expect(result['baseline'], containsPair('size', 1));
      expect(result['summary'], containsPair('inBaseline', 1));
    });

    test('fails on a violation that returns after its entry was removed: '
        'the entry is gone', () async {
      writeIn(project, 'lib/old.dart', '$firstAssertion$namedFunction');
      await runIn(project, ['check']);
      writeIn(
        project,
        'lib/old.dart',
        '$firstAssertion$secondAssertion$namedFunction',
      );

      final (:exitCode, :result) = await _checkedAsJson(project);

      expect(exitCode, 1);
      expect(_violationsOf(result), [(1, 'known'), (2, 'new'), (3, 'known')]);
      expect(baselineOf(project).size, 2);
    });

    test('takes an edited line for another violation: the old entry goes '
        'and the violation is new', () async {
      writeIn(
        project,
        'lib/old.dart',
        '${firstAssertion.replaceFirst('first', 'renamed')}'
            '$secondAssertion$namedFunction',
      );

      final (:exitCode, :result) = await _checkedAsJson(project);

      expect(exitCode, 1);
      expect(_violationsOf(result), [(1, 'new'), (2, 'known'), (3, 'known')]);
      expect(result['baseline'], containsPair('removedNow', 1));
    });

    test('knows a violation again after the lines around it moved', () async {
      writeIn(
        project,
        'lib/old.dart',
        '// A comment that moves every line down.\n\n'
            '$secondAssertion$namedFunction\n$firstAssertion',
      );

      final (:exitCode, :result) = await _checkedAsJson(project);

      expect(exitCode, 0);
      expect(_violationsOf(result), [(3, 'known'), (4, 'known'), (6, 'known')]);
      expect(result['baseline'], containsPair('removedNow', 0));
    });

    test('removes the entries of a file that is gone', () async {
      File(p.join(project, 'lib', 'old.dart')).deleteSync();

      final run = await runIn(project, ['check']);

      expect(run.exitCode, 0);
      expect(
        rowsOfBox(run.out, 'ok PASS').last,
        'Removed 3 entries that no longer match from assay_baseline.json.',
      );
      expect(baselineOf(project).size, 0);
    });

    test('removes the entry of a violation that a suppression hides '
        'now', () async {
      writeIn(
        project,
        'lib/old.dart',
        '// The value is checked by the caller.\n'
            '// ignore: assay/avoid_non_null_assertion\n'
            '$firstAssertion$secondAssertion$namedFunction',
      );

      final (:exitCode, :result) = await _checkedAsJson(project);

      expect(exitCode, 0);
      expect(_violationsOf(result), [(4, 'known'), (5, 'known')]);
      expect(result['baseline'], containsPair('removedNow', 1));
    });
  });

  group('check, against a baseline,', () {
    test('removes the entries of a rule the project switched off: its '
        'engine judged the file and found no such violation', () async {
      writeIn(
        project,
        'analysis_options.yaml',
        'include: package:assay_lints/core.yaml\n'
            'assay:\n'
            '  rules:\n'
            '    report_named_functions:\n'
            '      enabled: false\n',
      );

      final (:exitCode, :result) = await _checkedAsJson(project);

      expect(exitCode, 0);
      expect(_violationsOf(result), [(1, 'known'), (2, 'known')]);
      expect(result['baseline'], containsPair('removedNow', 1));
      expect(baselineOf(project).entries, {
        entryFor('avoid_non_null_assertion', firstAssertion),
        entryFor('avoid_non_null_assertion', secondAssertion),
      });
    });
  });

  group('check, against a baseline,', () {
    test('removes from the baseline as its file holds it when the command '
        'writes: what another run added while it judged stays, with its '
        'growth record', () async {
      final file = baselineFileOf(project);
      final before = file.readAsStringSync();
      writeIn(project, 'lib/new.dart', _thirdAssertion);
      await runIn(project, [
        'baseline',
        'update',
        '--add',
      ], now: theFirstDay.add(const Duration(days: 2)));
      final grown = file.readAsStringSync();
      file.writeAsStringSync(before);
      // Two of the three entries of the first day no longer match.
      writeIn(project, 'lib/old.dart', firstAssertion);
      final out = StringBuffer();

      final exitCode = await runAssay(
        ['check', '--reporter', 'json'],
        CommandEnvironment(
          workingDirectory: project,
          out: out,
          err: StringBuffer(),
          rules: RuleRegistry([
            // The other run writes while this one judges.
            _JudgesWhile(() => file.writeAsStringSync(grown)),
            const ReportNamedFunctions(),
          ]),
        ),
      );

      expect(exitCode, 0, reason: '$out');
      expect(
        (jsonDecode('$out') as Map<String, Object?>)['baseline'],
        allOf(containsPair('removedNow', 2), containsPair('size', 2)),
      );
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
  });

  group('check, against a baseline, never removes', () {
    test('the entry of a file it did not judge because the file is outside '
        'the given paths', () async {
      writeIn(project, 'lib/old.dart', 'int two() => 2;\n');
      final before = baselineFileOf(project).readAsStringSync();

      final (:exitCode, :result) = await _checkedAsJson(project, [
        'lib/clean.dart',
      ]);

      expect(exitCode, 0);
      expect(result['scope'], 'paths');
      expect(result['baseline'], containsPair('removedNow', 0));
      expect(result['baseline'], containsPair('size', 3));
      expect(baselineFileOf(project).readAsStringSync(), before);
    });

    test('the entry of a file that is gone when the file is outside the '
        'given paths', () async {
      File(p.join(project, 'lib', 'old.dart')).deleteSync();
      final before = baselineFileOf(project).readAsStringSync();

      final run = await runIn(project, ['check', 'lib/clean.dart']);

      expect(run.exitCode, 0);
      expect(baselineFileOf(project).readAsStringSync(), before);
    });

    test('the entry of a file it did not judge because the file does not '
        'compile', () async {
      writeIn(project, 'lib/old.dart', "int broken = 'no number';\n");
      final before = baselineFileOf(project).readAsStringSync();

      final (:exitCode, :result) = await _checkedAsJson(project);

      expect(exitCode, 1);
      expect(result['failedBecause'], ['compile_error']);
      expect(result['baseline'], containsPair('removedNow', 0));
      expect(baselineFileOf(project).readAsStringSync(), before);
    });

    test('the entry of a rule that belongs to another engine, such as an '
        'SDK lint', () async {
      final ofSdkLint = entryFor(
        'unused_local_variable',
        '  final unused = 1;\n',
        file: 'lib/clean.dart',
      );
      final recorded = baselineOf(project);
      baselineFileOf(project).writeAsStringSync(
        Baseline(
          growth: recorded.growth,
          entries: [...recorded.entries, ofSdkLint],
        ).toText(),
      );
      final before = baselineFileOf(project).readAsStringSync();

      final (:exitCode, :result) = await _checkedAsJson(project);

      expect(exitCode, 0);
      expect(result['baseline'], containsPair('removedNow', 0));
      expect(result['baseline'], containsPair('size', 4));
      expect(result['summary'], containsPair('inBaseline', 3));
      expect(baselineFileOf(project).readAsStringSync(), before);
    });
  });

  group('check --no-baseline', () {
    test('shows and judges everything as if there were no '
        'baseline', () async {
      final run = await runIn(project, ['check', '--no-baseline']);

      expect(run.exitCode, 1);
      expect(rowsOfBox(run.out, 'Violations').skip(2), [
        'lib/old.dart  3 violations',
        'x  1:31  avoid_non_null_assertion  blocking',
        'x  2:32  avoid_non_null_assertion  blocking',
        '!  3:1   report_named_functions    advisory',
      ]);
      expect(rowsOfBox(run.out, 'Rules').skip(2), [
        'avoid_non_null_assertion  blocking      2',
        "  The '!' operator throws at run time when the value is null.",
        "  -> Handle the null case: test for null, or use '??', '?.' or a "
            'null-check pattern.',
        '',
        'report_named_functions    advisory      1',
        '  A function has a reported name.',
        '  -> Rename the function.',
      ]);
      expect(rowsOfBox(run.out, 'x FAIL'), [
        '2 blocking * 1 advisory * 1 of 2 files',
        '-> Next: fix the blocking violations, then run `assay check` again.',
      ]);
    });

    test('writes a result that names no baseline', () async {
      final (:exitCode, :result) = await _checkedAsJson(project, [
        '--no-baseline',
      ]);

      expect(exitCode, 1);
      expect(_violationsOf(result), [(1, null), (2, null), (3, null)]);
      expect(result['summary'], containsPair('inBaseline', 0));
      expect(result, isNot(contains('baseline')));
    });

    test('removes nothing', () async {
      writeIn(project, 'lib/old.dart', 'int two() => 2;\n');
      final before = baselineFileOf(project).readAsStringSync();

      final run = await runIn(project, ['check', '--no-baseline']);

      expect(run.exitCode, 0);
      expect(run.out, isNot(contains('Removed')));
      expect(baselineFileOf(project).readAsStringSync(), before);
    });

    test('does not read the baseline file: one that cannot be read is no '
        'error', () async {
      baselineFileOf(project).writeAsStringSync('not a baseline');

      final run = await runIn(project, ['check', '--no-baseline']);

      expect(run.exitCode, 1);
      expect(run.out, isNot(contains('Configuration errors')));
      expect(titlesIn(run.out), contains('Violations'));
    });
  });

  group('check, in a project whose baseline file cannot be read,', () {
    final unreadable = {
      'is not JSON': 'not a baseline',
      'is empty': '',
      'is of another schema version':
          '{"schema": "assay.baseline/2", "growth": [], "entries": []}\n',
      'has no entries': '{"schema": "assay.baseline/1", "growth": []}\n',
    };
    for (final MapEntry(key: what, value: text) in unreadable.entries) {
      test('exits with 2 and judges nothing when the file $what: it is '
          'never an empty baseline', () async {
        baselineFileOf(project).writeAsStringSync(text);

        final run = await runIn(project, ['check']);

        expect(run.exitCode, 2);
        expect(titlesIn(run.out), [
          'assay check',
          'x Configuration errors',
          'x FAIL',
        ]);
        expect(rowsOfBox(run.out, 'assay check').last, 'Files   0');
        expect(rowsOfBox(run.out, 'x Configuration errors').take(2), [
          'assay_baseline.json',
          startsWith('  The baseline file cannot be read: '),
        ]);
        expect(run.out, isNot(contains('avoid_non_null_assertion')));
        expect(rowsOfBox(run.out, 'x FAIL'), [
          '1 configuration error * nothing was judged',
          '-> Next: correct the configuration errors, then run `assay check` '
              'again.',
        ]);
        expect(baselineFileOf(project).readAsStringSync(), text);
      });
    }

    test('names the baseline file as the place of the configuration error '
        'in its result', () async {
      baselineFileOf(project).writeAsStringSync('not a baseline');

      final (:exitCode, :result) = await _checkedAsJson(project);

      expect(exitCode, 2);
      expect(result['failedBecause'], ['configuration_error']);
      expect(jsonObject(result['config'])['errors'], [
        {
          'file': 'assay_baseline.json',
          'key': null,
          'message': startsWith('The baseline file cannot be read: '),
        },
      ]);
      expect(result, isNot(contains('baseline')));
      expect(mismatches(result, readResultSchema()), isEmpty);
    });

    test('exits with 2 when the baseline file is a directory', () async {
      baselineFileOf(project).deleteSync();
      Directory(baselineFileOf(project).path).createSync();

      final run = await runIn(project, ['check']);

      expect(run.exitCode, 2);
      expect(
        rowsOfBox(run.out, 'x Configuration errors').first,
        'assay_baseline.json',
      );
    });
  });

  group('check, when it cannot write the baseline file,', () {
    test('exits with 3, names the file and the cause on standard error, '
        'and does not lose the verdict', () async {
      writeIn(project, 'lib/old.dart', firstAssertion);
      final before = baselineFileOf(project).readAsStringSync();
      // A directory that takes no new file takes no new baseline file.
      Process.runSync('chmod', ['a-w', project]);
      addTearDown(() => Process.runSync('chmod', ['u+w', project]));

      final run = await runIn(project, ['check']);

      expect(run.exitCode, 3);
      expect(
        rowsOfBox(run.out, 'ok PASS').first,
        '0 blocking * 0 advisory * 0 of 2 files * 1 in the baseline',
      );
      expect(run.err.split('\n'), [
        startsWith(
          'assay could not write the baseline to `assay_baseline.json`: ',
        ),
        'ok PASS  0 blocking * 0 advisory * 0 of 2 files * 1 in the baseline',
        '',
      ]);
      expect(baselineFileOf(project).readAsStringSync(), before);
    }, testOn: '!windows');
  });

  group('check, in a project with no baseline file,', () {
    test('judges as before: every blocking violation fails it, and its '
        'result names no baseline', () async {
      baselineFileOf(project).deleteSync();

      final (:exitCode, :result) = await _checkedAsJson(project);

      expect(exitCode, 1);
      expect(_violationsOf(result), [(1, null), (2, null), (3, null)]);
      expect(result, isNot(contains('baseline')));
      expect(baselineFileOf(project).existsSync(), isFalse);
    });
  });
}
