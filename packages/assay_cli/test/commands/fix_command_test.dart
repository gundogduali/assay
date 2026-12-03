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
+- assay fix --------------------------------------------------------------------------------------+
| Preset  recommended (development variant)                                                        |
| Rules   115                                                                                      |
| Files   4                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- To fix -------------------------------------------------------------------------- 4 in 2 files -+
|    Line  Rule                   Fix                                                              |
|    --------------------------------------------------------------------------------------------- |
| lib/names.dart  3 to fix                                                                         |
| +  3:3   no_commented_out_code  Delete the commented-out code                                    |
|          - 3 |   /* names.clear(); */                                                            |
| +  5:17  no_commented_out_code  Delete the commented-out code                                    |
|          - 5 |   store(names); // print(names);                                                  |
|          + 5 |   store(names);                                                                   |
| +  11:1  no_commented_out_code  Delete the commented-out code                                    |
|          - 10 |                                                                                  |
|          - 11 | // void load() {                                                                 |
|          - 12 | //   store([]);                                                                  |
|          - 13 | // }                                                                             |
|                                                                                                  |
| lib/prices.dart  1 to fix                                                                        |
| +  7:3   no_commented_out_code  Delete the commented-out code                                    |
|          - 7 |   // for (var index = 0; index < prices.length; index++) {                        |
|          - 8 |   //   sum += prices[index];                                                      |
|          - 9 |   // }                                                                            |
+--------------------------------------------------------------------------------------------------+

+- Dry run ----------------------------------------------------------------------------------------+
| Would fix 4 violations in 2 files. Nothing was written.                                          |
+--------------------------------------------------------------------------------------------------+
''');
      expect(run.err, isEmpty);
      expectBoxesOfWidth(run.out, 100);
      expect(_filesOf(root), before);
    });

    test('removes every piece of commented-out code that check reports, '
        'prints what it changed per file and exits with 0; the project '
        'still compiles, and check reports none of it any more', () async {
      final before = _filesOf(root);

      final run = await _run(['fix'], root);

      expect(run.exitCode, 0);
      expect(run.out, '''
+- assay fix --------------------------------------------------------------------------------------+
| Preset  recommended (development variant)                                                        |
| Rules   115                                                                                      |
| Files   4                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- Fixed --------------------------------------------------------------------------- 4 in 2 files -+
|    Line  Rule                   Fix                                                              |
|    --------------------------------------------------------------------------------------------- |
| lib/names.dart  3 fixed                                                                          |
| +  3:3   no_commented_out_code  Delete the commented-out code                                    |
| +  5:17  no_commented_out_code  Delete the commented-out code                                    |
| +  11:1  no_commented_out_code  Delete the commented-out code                                    |
|                                                                                                  |
| lib/prices.dart  1 fixed                                                                         |
| +  7:3   no_commented_out_code  Delete the commented-out code                                    |
+--------------------------------------------------------------------------------------------------+

+- ok Done ----------------------------------------------------------------------------------------+
| Fixed 4 violations in 2 files.                                                                   |
+--------------------------------------------------------------------------------------------------+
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
+- assay fix --------------------------------------------------------------------------------------+
| Preset  recommended (development variant)                                                        |
| Rules   115                                                                                      |
| Files   4                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- ok Done ----------------------------------------------------------------------------------------+
| Nothing was fixed.                                                                               |
+--------------------------------------------------------------------------------------------------+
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
      expect(rowsOfBox(run.out, 'ok Done'), ['Fixed 1 violation in 1 file.']);
      final after = _filesOf(root);
      expect(after['lib/prices.dart'], isNot(before['lib/prices.dart']));
      expect(after['lib/names.dart'], before['lib/names.dart']);
    });
  });

  group('fix --rule setstate_after_await, on a fixture project that uses '
      'Flutter,', () {
    late String root;

    setUp(() async {
      // The tests of the presets copy the same fixture, and can run beside
      // these: the copy here has a path of its own.
      root = await copyOfFixture('ladder_project', name: 'ladder_project_fix');
    });

    test('with --dry-run prints the check it would add and writes '
        'nothing', () async {
      final before = _filesOf(root);

      final run = await _run([
        'fix',
        '--rule',
        'setstate_after_await',
        '--dry-run',
      ], root);

      expect(run.exitCode, 0);
      expect(
        run.out,
        endsWith('''
+- To fix --------------------------------------------------------------------------- 1 in 1 file -+
|    Line  Rule                  Fix                                                               |
|    --------------------------------------------------------------------------------------------- |
| lib/counter.dart  1 to fix                                                                       |
| +  15:5  setstate_after_await  Add 'if (!mounted) return;' before the call                       |
|          - 15 |     setState(() {                                                                |
|          + 15 |     if (!mounted) return;                                                        |
|          + 16 |     setState(() {                                                                |
+--------------------------------------------------------------------------------------------------+

+- Dry run ----------------------------------------------------------------------------------------+
| Would fix 1 violation in 1 file. Nothing was written.                                            |
+--------------------------------------------------------------------------------------------------+
'''),
      );
      expect(run.err, isEmpty);
      expectBoxesOfWidth(run.out, 100);
      expect(_filesOf(root), before);
    });

    test('adds the check before the setState, changes nothing else, and '
        'check reports the rule there no more', () async {
      final before = _filesOf(root);

      final run = await _run(['fix', '--rule', 'setstate_after_await'], root);

      expect(run.exitCode, 0);
      expect(rowsOfBox(run.out, 'ok Done'), ['Fixed 1 violation in 1 file.']);
      final after = _filesOf(root);
      expect(
        after['lib/counter.dart'],
        before['lib/counter.dart']?.replaceFirst(
          '    setState(',
          '    if (!mounted) return;\n    setState(',
        ),
      );
      expect(
        {...after}..remove('lib/counter.dart'),
        {...before}..remove('lib/counter.dart'),
      );

      final check = await _run(['check', '--reporter', 'json'], root);
      final result = jsonDecode(check.out) as Map<String, Object?>;
      final rules = [
        for (final violation in result['violations'] as List<Object?>? ?? [])
          if (violation case {'rule': final String rule}) rule,
      ];
      expect(rules, isNotEmpty);
      expect(rules, isNot(contains('setstate_after_await')));
    });
  });

  group('fix, on a fixture project with one violation of each of the three '
      'rules that have a fix,', () {
    late String root;

    setUp(() async {
      root = await copyOfFixture('three_fixes_project');
    });

    test('repairs all three in one run, changes nothing else, and check '
        'reports nothing afterwards', () async {
      final run = await _run(['fix'], root);

      expect(run.exitCode, 0);
      expect(rowsOfBox(run.out, 'ok Done'), ['Fixed 3 violations in 1 file.']);
      expect(run.err, isEmpty);
      expect(_filesOf(root)['lib/search.dart'], _searchFixed);

      final check = await _run(['check', '--reporter', 'json'], root);
      final result = jsonDecode(check.out) as Map<String, Object?>;
      expect(result['compileErrors'], isEmpty);
      expect(result['violations'], isEmpty);
      expect(check.exitCode, 0);

      final again = await _run(['fix'], root);
      expect(rowsOfBox(again.out, 'ok Done'), ['Nothing was fixed.']);
    });

    test('with --rule dispose_owned_resources --dry-run prints the dispose '
        'it would add and writes nothing', () async {
      final before = _filesOf(root);

      final run = await _run([
        'fix',
        '--rule',
        'dispose_owned_resources',
        '--dry-run',
      ], root);

      expect(run.exitCode, 0);
      expect(
        run.out,
        endsWith('''
+- To fix --------------------------------------------------------------------------- 1 in 1 file -+
|    Line  Rule                     Fix                                                            |
|    --------------------------------------------------------------------------------------------- |
| lib/search.dart  1 to fix                                                                        |
| +  13:9  dispose_owned_resources  Release the State's resources in 'dispose'                     |
|          - 14 |   int _searches = 0;                                                             |
|          + 14 |   int _searches = 0;                                                             |
|          + 15 |                                                                                  |
|          + 16 |   @override                                                                      |
|          + 17 |   void dispose() {                                                               |
|          + 18 |     _query.dispose();                                                            |
|          + 19 |     super.dispose();                                                             |
|          + 20 |   }                                                                              |
+--------------------------------------------------------------------------------------------------+

+- Dry run ----------------------------------------------------------------------------------------+
| Would fix 1 violation in 1 file. Nothing was written.                                            |
+--------------------------------------------------------------------------------------------------+
'''),
      );
      expect(run.err, isEmpty);
      expectBoxesOfWidth(run.out, 100);
      expect(_filesOf(root), before);
    });
  });

  group('fix --dry-run, on a terminal,', () {
    late String root;

    setUpAll(() async {
      root = await copyOfFixture('fix_project', name: 'fix_project_widths');
    });

    for (final width in [60, 100, 120]) {
      for (final form in formsOnATerminal) {
        test('makes every line of a box as wide as its frame on a terminal '
            'of $width columns, in the form ${form.name}, and breaks a line '
            'of code that does not fit', () async {
          final out = StringBuffer();
          await runAssay(
            ['fix', '--dry-run', '--color', form.colour],
            CommandEnvironment(
              workingDirectory: root,
              out: out,
              err: StringBuffer(),
              outIsTerminal: true,
              noColour: form.noColour,
              terminalColumns: width,
            ),
          );

          expectBoxesOfWidth('$out', width);
          expect(withoutColour('$out'), contains('prices.length;'));
        });
      }
    }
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
            '$says The rules with a fix are: return_unawaited_in_try, '
            'missing_throw, json_number_cast_to_double, truncating_comparator, '
            'no_commented_out_code, '
            'duplicate_pattern_alternative, duplicate_cascade_assignment, '
            'constant_condition, cast_to_extension_type, '
            'complete_error_without_stack_trace, tear_off_in_string, '
            'overwritten_before_read, doubled_slash_in_uri, '
            'duplicate_test_assertion, call_method_written_out, one_element_collection_read_back, compare_to_for_equality, continue_at_loop_end, empty_enum_constant_arguments, extends_object_written_out, local_variable_only_copied, foldable_negation, return_at_function_end, super_call_written_out, cast_to_own_type, catch_only_rethrows, '
            'mixin_applied_again, spread_of_empty_collection, '
            'keyword_on_wildcard, contains_on_map_keys, '
            'inline_pragma_without_body, where_tested_for_emptiness, '
            'typed_source_copied_with_from, null_guarded_spread, '
            'pattern_only_tests_null, wildcard_type_matches_everything, '
            'ambiguous_if_null_grouping, else_after_leaving_branch, '
            'inferable_type_arguments_written_out, '
            'named_positional_record_field, static_field_without_shorthand, '
            'constructor_could_be_const, weak_random_for_secret, '
            'mutating_cascade_assigned, remainder_for_wrapping, '
            'setstate_after_await, '
            'dispose_owned_resources, '
            'lifecycle_super_call_order, gesture_detector_without_handler, '
            'media_query_of_for_one_property, gap_boxes_instead_of_spacing.\n',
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

/// The source of the fixture `three_fixes_project` once `assay fix` has
/// repaired it.
const _searchFixed = r'''
import 'package:flutter/widgets.dart';

/// A field to search in, and how often it was searched.
class Search extends StatefulWidget {
  /// Creates the search field.
  const Search({super.key});

  @override
  State<Search> createState() => _SearchState();
}

class _SearchState extends State<Search> {
  final _query = TextEditingController();
  int _searches = 0;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    setState(() {
      _searches += 1;
    });
  }

  @override
  Widget build(BuildContext context) =>
      GestureDetector(onTap: _search, child: Text('$_searches ${_query.text}'));
}

/// How many searches [counts] add up to.
int total(List<int> counts) {
  var sum = 0;
  for (final count in counts) {
    sum += count;
  }
  return sum;
}
''';
