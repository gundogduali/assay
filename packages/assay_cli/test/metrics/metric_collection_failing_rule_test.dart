/// The metric collection where a rule throws while it judges a file, or a
/// fix while it says whether it is available: the file is not measured, as
/// `check` does not judge it, with the same reason.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/memory_project.dart';
import '../support/test_rules.dart';

/// What makes [_FailsOnMarkedFiles] fail on a file: a comment that holds
/// it.
const _marked = '// fails here';

/// A test rule that throws while it judges a file that holds [_marked],
/// and reports nothing elsewhere.
final class _FailsOnMarkedFiles extends Rule {
  const _FailsOnMarkedFiles();

  @override
  String get name => 'fails_on_marked_files';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'Nothing is wrong.';

  @override
  String get howToFix => 'Nothing is to be done.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (unit.content.contains(_marked)) {
      throw StateError('The rule broke.');
    }
    return const [];
  }
}

final RuleRegistry _rules = RuleRegistry(const [
  MaxParameters(),
  DeclareIntsAsNum(isAvailableAt: throwInsteadOfSaying),
  _FailsOnMarkedFiles(),
]);

/// A function with one parameter over the limit of `max_parameters`.
const _overLimit = 'int f(int a, int b, int c, int d, int e) => a;\n';

const Map<String, String> _files = {
  'analysis_options.yaml': adoptsPreset,
  'lib/a_measured.dart': _overLimit,
  'lib/b_fix_fails.dart': 'var count = 1;\n$_overLimit',
  'lib/c_rule_fails.dart': '$_marked\n$_overLimit',
};

void main() {
  group('the metric collection, where a rule throws while it judges a file '
      'or a fix while it says whether it is available,', () {
    late AssayResult measured;
    late AssayResult judged;

    setUpAll(() async {
      final project = memoryProject(
        _files,
        rulesOn: [for (final rule in _rules.rules) rule.name],
      );
      addTearDown(project.dispose);
      final engine = Engine(rules: _rules);
      final configuration = project.readConfiguration(_rules);
      measured = await MetricCollection(engine).collect(project, configuration);
      judged = await engine.judge(project, configuration);
    });

    test('lists the file as not measured, with the reason check gives for '
        'not judging it', () {
      expect(
        [for (final file in measured.files) '${file.path} ${file.status.key}'],
        [
          'lib/a_measured.dart judged',
          'lib/b_fix_fails.dart not_judged',
          'lib/c_rule_fails.dart not_judged',
        ],
      );
      expect(
        [for (final file in measured.files) '${file.path} ${file.status.key}'],
        [for (final file in judged.files) '${file.path} ${file.status.key}'],
      );
      expect(
        [for (final error in measured.compileErrors) error.message],
        [for (final error in judged.compileErrors) error.message],
      );
      expect(
        [for (final error in measured.compileErrors) error.code],
        [CompileError.ruleFailed, CompileError.ruleFailed],
      );
    });

    test('measures nothing in it, so that a value over its limit is one '
        'that check reports', () {
      final report =
          measured.metrics ?? (fail('The result has no metric report.'));

      expect(
        [for (final file in report.files) file.path],
        ['lib/a_measured.dart'],
      );
      expect(
        [
          for (final item in report.itemsOf(Metric.parameterCount))
            if (item.value.isOverLimit) '${item.file}:${item.line}',
        ],
        [
          for (final violation in judged.violations)
            if (violation.rule == 'max_parameters')
              '${violation.file}:${violation.range.startLine}',
        ],
      );
    });
  });
}
