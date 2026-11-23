import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/fixture_copy.dart';
import '../support/fixtures.dart';

void main() {
  group('fix, on a fixture project with commented-out code in several '
      'files,', () {
    late String root;

    setUp(() async {
      root = await copyOfFixture('fix_project');
    });

    test('with --dry-run prints every edit it would make, by file and '
        'place, exits with 0 and writes nothing', () async {
      final before = _filesOf(root);

      final run = await _run(['fix', '--dry-run'], root);

      expect(run.exitCode, 0);
      expect(run.out, '''
assay fix * recommended (development variant) * 24 rules * 4 files

lib/names.dart                           [3 to fix]
  + 3:3   no_commented_out_code: Delete the commented-out code
      - 3 |   /* names.clear(); */ names.sort();
      + 3 |   names.sort();
  + 4:17  no_commented_out_code: Delete the commented-out code
      - 4 |   store(names); // print(names);
      + 4 |   store(names);
  + 10:1  no_commented_out_code: Delete the commented-out code
      -  9 |
      - 10 | // void load() {
      - 11 | //   store([]);
      - 12 | // }

lib/prices.dart                          [1 to fix]
  + 7:3  no_commented_out_code: Delete the commented-out code
      - 7 |   // for (var index = 0; index < prices.length; index++) {
      - 8 |   //   sum += prices[index];
      - 9 |   // }

Dry run  Would fix 4 violations in 2 files. Nothing was written.
''');
      expect(run.err, isEmpty);
      expect(widestLine(run.out), lessThanOrEqualTo(80));
      expect(_filesOf(root), before);
    });

    test('removes every piece of commented-out code that check reports, '
        'prints what it changed per file and exits with 0; the project '
        'still compiles, and check reports none of it any more', () async {
      final before = _filesOf(root);

      final run = await _run(['fix'], root);

      expect(run.exitCode, 0);
      expect(run.out, '''
assay fix * recommended (development variant) * 24 rules * 4 files

lib/names.dart                           [3 fixed]
  + 3:3   no_commented_out_code: Delete the commented-out code
  + 4:17  no_commented_out_code: Delete the commented-out code
  + 10:1  no_commented_out_code: Delete the commented-out code

lib/prices.dart                          [1 fixed]
  + 7:3  no_commented_out_code: Delete the commented-out code

Done  Fixed 4 violations in 2 files.
''');
      expect(run.err, isEmpty);
      final after = _filesOf(root);
      expect(after['lib/names.dart'], '''
/// Sorts [names] and stores them.
void save(List<String> names) {
  names.sort();
  store(names);
}

/// Stores [names], and says how many it stored.
int store(List<String> names) => names.length;
''');
      expect(after['lib/prices.dart'], '''
/// The sum of [prices].
int total(List<int> prices) {
  var sum = 0;
  for (final price in prices) {
    sum += price;
  }
  return sum;
}
''');
      // What a suppression hides, what an excluded path holds and what is
      // prose stay as they were.
      for (final file in [
        'lib/kept.dart',
        'lib/legacy/old.dart',
        'lib/notes.dart',
      ]) {
        expect(after[file], before[file], reason: file);
      }
      expect(
        Directory(p.join(root, '.dart_tool', 'assay')).listSync(),
        isEmpty,
      );

      final check = await _run(['check', '--reporter', 'json'], root);
      final result = jsonDecode(check.out) as Map<String, Object?>;
      expect(result['compileErrors'], isEmpty);
      expect(result['violations'], isEmpty);
      expect(check.exitCode, 0);
    });

    test('changes nothing on a second run', () async {
      await _run(['fix'], root);
      final fixed = _filesOf(root);

      final again = await _run(['fix'], root);

      expect(again.exitCode, 0);
      expect(again.out, '''
assay fix * recommended (development variant) * 24 rules * 4 files

Done  Nothing was fixed.
''');
      expect(_filesOf(root), fixed);
    });

    test('fixes only the given paths with only the named rule', () async {
      final before = _filesOf(root);

      final run = await _run([
        'fix',
        '--rule',
        'no_commented_out_code',
        'lib/prices.dart',
      ], root);

      expect(run.exitCode, 0);
      expect(run.out, contains('Done  Fixed 1 violation in 1 file.'));
      final after = _filesOf(root);
      expect(after['lib/prices.dart'], isNot(before['lib/prices.dart']));
      expect(after['lib/names.dart'], before['lib/names.dart']);
    });
  });

  group('fix', () {
    test('ends with a usage error on a rule that has no fix, and on a name '
        'of no rule, and names the rules that have one', () async {
      for (final (rule, says) in [
        ('avoid_dynamic', 'The rule `avoid_dynamic` has no fix.'),
        ('no_such_rule', 'There is no rule named `no_such_rule`.'),
      ]) {
        final run = await _run([
          'fix',
          '--rule',
          rule,
        ], fixtureProject('clean_project'));

        expect(run.exitCode, 2, reason: rule);
        expect(
          run.err,
          startsWith(
            '$says The rules with a fix are: no_commented_out_code.\n',
          ),
        );
        expect(run.out, isEmpty);
      }
    });

    test('ends with a usage error on a path outside the project', () async {
      final run = await _run(['fix', '..'], fixtureProject('clean_project'));

      expect(run.exitCode, 2);
      expect(run.err, startsWith('The path `..` is outside the project.\n'));
    });

    test('ends with 2 on a configuration error, and writes nothing', () async {
      final root = fixtureProject('misconfigured_project');
      final before = _filesOf(root);

      final run = await _run(['fix'], root);

      expect(run.exitCode, 2);
      expect(run.out, contains('Configuration errors'));
      expect(_filesOf(root), before);
    });
  });
}

/// The text of each Dart file below [root], by its path relative to it,
/// with forward slashes.
Map<String, String> _filesOf(String root) => {
  for (final file in Directory(
    root,
  ).listSync(recursive: true).whereType<File>())
    if (p.extension(file.path) == '.dart')
      p.posix.joinAll(p.split(p.relative(file.path, from: root))): file
          .readAsStringSync(),
};

typedef _Run = ({int exitCode, String out, String err});

/// Runs the command-line program with [arguments] in [workingDirectory].
Future<_Run> _run(List<String> arguments, String workingDirectory) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    CommandEnvironment(workingDirectory: workingDirectory, out: out, err: err),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
