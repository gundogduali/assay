import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/memory_project.dart';
import '../support/test_rules.dart';

void main() {
  /// What the fixes of [rules] do in a project of [files], under the root
  /// options file [options], limited to the fixes of [fixedRules] where it
  /// is given.
  Future<FixPlan> planOf(
    Map<String, String> files, {
    List<Rule> rules = const [NoCommentedOutCode(), DeclareIntsAsNum()],
    String options = '',
    Set<String>? fixedRules,
  }) async {
    final registry = RuleRegistry(rules);
    final project = memoryProject(
      {'analysis_options.yaml': '$adoptsPreset$options', ...files},
      rulesOn: [for (final rule in rules) rule.name],
    );
    try {
      return await Fixer(rules: registry).plan(
        project,
        project.readConfiguration(registry),
        fixedRules: fixedRules,
      );
    } finally {
      await project.dispose();
    }
  }

  /// What the plan says of the file at [file], a path relative to the
  /// project root.
  FileFixes fileOf(FixPlan plan, String file) =>
      plan.files.singleWhere((fixes) => fixes.file == file);

  group('the fixes of a project', () {
    test('are the fixes of every rule with a fix, the fixes of one file '
        'applied to its text in one pass', () async {
      final plan = await planOf({
        'lib/a.dart': '''
var count = 1;
// count++;
var other = 2;
''',
      });

      final file = fileOf(plan, 'lib/a.dart');
      expect(file.after, '''
num count = 1;
num other = 2;
''');
      expect(file.fixed.applied.map((fix) => fix.violation.rule), [
        'declare_ints_as_num',
        'no_commented_out_code',
        'declare_ints_as_num',
      ]);
      expect(file.before, startsWith('var count'));
    });

    test('are limited to the fixes of the rules named', () async {
      final plan = await planOf(
        {'lib/a.dart': 'var count = 1;\n// count++;\n'},
        fixedRules: {'no_commented_out_code'},
      );

      expect(fileOf(plan, 'lib/a.dart').after, 'var count = 1;\n');
    });

    test('mark the violations of a rule with a fix as having one, and those '
        'of another rule as having none', () async {
      final plan = await planOf(
        {'lib/a.dart': 'var count = 1;\ndynamic value;\n'},
        rules: const [DeclareIntsAsNum(), AvoidDynamic()],
      );

      expect(
        {
          for (final violation in plan.judged.violations)
            violation.rule: violation.fixAvailable,
        },
        {'declare_ints_as_num': true, 'avoid_dynamic': false},
      );
    });

    test('leave a violation for which the fix is not available alone, and '
        'mark it as having no fix, as the result marks a violation of a rule '
        'without one', () async {
      final plan = await planOf(
        {'lib/a.dart': 'var kept = 1;\nvar fixed = 2;\n'},
        rules: const [DeclareIntsAsNum(isAvailableAt: exceptForKept)],
      );

      expect(
        {
          for (final violation in plan.judged.violations)
            violation.range.startLine: violation.fixAvailable,
        },
        {1: false, 2: true},
      );
      final file = fileOf(plan, 'lib/a.dart');
      expect(file.after, 'var kept = 1;\nnum fixed = 2;\n');
      expect(file.notFixed, isEmpty);
    });

    test('leave a file alone, as not judged, where the fix throws while it '
        'says whether it is available', () async {
      final plan = await planOf(
        {'lib/a.dart': 'var count = 1;\n// count++;\n'},
        rules: const [
          NoCommentedOutCode(),
          DeclareIntsAsNum(isAvailableAt: throwInsteadOfSaying),
        ],
      );

      expect(plan.files, isEmpty);
      expect(
        plan.judged.compileErrors.single.message,
        contains('the rule `declare_ints_as_num` failed'),
      );
    });

    test('leave a violation that a suppression hides alone', () async {
      final plan = await planOf({
        'lib/a.dart': '''
// ignore: declare_ints_as_num
var kept = 1;
var fixed = 2;
''',
      });

      expect(fileOf(plan, 'lib/a.dart').after, '''
// ignore: declare_ints_as_num
var kept = 1;
num fixed = 2;
''');
    });

    test('leave a file that is excluded alone', () async {
      final plan = await planOf({
        'lib/excluded/a.dart': 'var count = 1;\n',
        'lib/b.dart': '// f();\n',
      }, options: 'assay:\n  exclude:\n    - lib/excluded/**\n');

      expect(plan.files.map((file) => file.file), ['lib/b.dart']);
    });

    test('leave a file that does not compile alone', () async {
      final plan = await planOf({
        'lib/broken.dart': 'var count = 1;\n// f();\nint broken() => "";\n',
      });

      expect(plan.files, isEmpty);
      expect(plan.judged.compileErrors.map((error) => error.file), [
        'lib/broken.dart',
      ]);
    });

    test('apply the fixes of two violations that write the same edit both, '
        'and the edit once', () async {
      final plan = await planOf({'lib/a.dart': 'var first = 1, second = 2;\n'});

      final file = fileOf(plan, 'lib/a.dart');
      expect(file.after, 'num first = 1, second = 2;\n');
      expect(file.fixed.applied.map((fix) => fix.violation.range.startColumn), [
        5,
        16,
      ]);
      expect(file.fixed.leftOver, isEmpty);
    });

    test('leave a fix that overlaps another fix for the next run, which '
        'finds nothing more to fix', () async {
      final plan = await planOf(
        {'lib/a.dart': 'var first = 1, second = 2;\n'},
        rules: const [DeclareIntsAsNum(write: declareAsNumOrObject)],
      );

      final file = fileOf(plan, 'lib/a.dart');
      expect(file.after, 'num first = 1, second = 2;\n');
      expect(file.fixed.applied.map((fix) => fix.violation.range.startColumn), [
        5,
      ]);
      expect(
        file.fixed.leftOver.map((fix) => fix.violation.range.startColumn),
        [16],
      );

      final next = await planOf({'lib/a.dart': file.after});
      expect(next.files, isEmpty);
    });

    test('name a violation whose fix writes no edit, or throws, with the '
        'reason, and still apply the other fixes', () async {
      for (final (write, reason) in [
        (writeNothing, 'found nothing it could change safely'),
        (throwInstead, 'the fix failed with `Bad state: A defect of the fix.`'),
      ]) {
        final plan = await planOf(
          {'lib/a.dart': 'var count = 1;\n// count++;\n'},
          rules: [
            const NoCommentedOutCode(),
            DeclareIntsAsNum(write: write),
          ],
        );

        final file = fileOf(plan, 'lib/a.dart');
        expect(file.after, 'var count = 1;\n');
        expect(file.notFixed.single.violation.rule, 'declare_ints_as_num');
        expect(file.notFixed.single.reason, contains(reason));
      }
    });
  });
}
