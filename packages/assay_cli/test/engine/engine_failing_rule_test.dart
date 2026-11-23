/// The engine where a rule throws while it judges a file: the file is not
/// judged, with the rule and what it threw as the reason, and the run goes
/// on with the other rules and the other files.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/configuration_marks.dart';
import '../support/gate_runs.dart';
import '../support/memory_project.dart';
import '../support/temporary_project.dart';
import '../support/test_rules.dart';
import '../support/throwaway_repository.dart';

/// What makes [_FailsOnMarkedFiles] fail on a file: a comment that holds
/// it.
const _marked = '// fails here';

/// A test rule that fails while it judges a file that holds [_marked]:
/// it does what [fails] does, which throws. It reports nothing elsewhere.
final class _FailsOnMarkedFiles extends Rule {
  const _FailsOnMarkedFiles(this.name, this.fails);

  @override
  final String name;

  /// What goes wrong in the rule.
  final void Function() fails;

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
    if (unit.content.contains(_marked)) fails();
    return const [];
  }
}

/// Throws an exception whose text has two lines.
void _breaks() => throw StateError('The rule broke.\nAt once.');

/// Overflows the stack, as a rule does that walks too deep a tree: what
/// is thrown is an error, and no exception.
void _overflows() => _depthOf(0);

int _depthOf(int level) => 1 + _depthOf(level + 1);

final RuleRegistry _rules = RuleRegistry(const [
  _FailsOnMarkedFiles('breaks', _breaks),
  _FailsOnMarkedFiles('overflows', _overflows),
  ReportNamedFunctions(),
]);

const Map<String, String> _files = {
  'analysis_options.yaml': adoptsPreset,
  'lib/a_first.dart': 'void target() {}\n',
  'lib/failing.dart': '$_marked\nvoid target() {}\n',
  'lib/z_last.dart': 'void target() {}\n',
};

void main() {
  group('the engine, where a rule throws while it judges a file,', () {
    late AssayResult result;

    setUpAll(() async {
      final project = memoryProject(
        _files,
        rulesOn: [for (final rule in _rules.rules) rule.name],
      );
      addTearDown(project.dispose);
      result = await Engine(
        rules: _rules,
      ).judge(project, project.readConfiguration(_rules));
    });

    test('does not judge the file, and judges the files before it and '
        'after it', () {
      expect(
        [for (final file in result.files) '${file.path} ${file.status.key}'],
        [
          'lib/a_first.dart judged',
          'lib/failing.dart not_judged',
          'lib/z_last.dart judged',
        ],
      );
      expect(result.filesNotJudged, 1);
      expect(result.verdict, Verdict.fail);
    });

    test('says why where the compile errors of a file stand: one reason '
        'for each rule that failed, which names the rule and says in one '
        'line what it threw, an error like any exception', () {
      expect(
        [
          for (final error in result.compileErrors)
            '${error.code} ${error.file}:${error.range}: ${error.message}',
        ],
        [
          'rule_failed lib/failing.dart:1:1-1:1: assay could not judge this '
              'file: the rule `breaks` failed while it judged the file, with '
              '`Bad state: The rule broke.` That is a defect of the rule, '
              'not of the file.',
          'rule_failed lib/failing.dart:1:1-1:1: assay could not judge this '
              'file: the rule `overflows` failed while it judged the file, '
              'with `Stack Overflow` That is a defect of the rule, not of '
              'the file.',
        ],
      );
    });

    test('reports no violation in the file, also none of a rule that did '
        'not fail, and every violation in the other files', () {
      expect(
        [
          for (final violation in result.violations)
            '${violation.rule} ${violation.file}',
        ],
        [
          'report_named_functions lib/a_first.dart',
          'report_named_functions lib/z_last.dart',
        ],
      );
      expect(result.hiddenViolations, isEmpty);
      expect(result.suppressions, isEmpty);
    });
  });

  group('the gate, where a rule throws while it judges a changed file,', () {
    test('fails with the file as not judged, and says which rule failed: '
        'a changed file never passes unjudged, and the run does not end '
        'as one that could not run', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        ...presetPackageWith(_rules),
        ..._files,
      });
      observe(root);
      recordFileTouch(
        projectRoot: root,
        touch: const FileTouch(
          session: 'abc123',
          file: 'lib/failing.dart',
          change: FileWritten(existedBefore: true),
        ),
        means: ObservationMeans(
          configurationMark: markOf(root),
          now: () => theDayOfTheGate,
          git: hermeticGit,
        ),
      );

      final run = await runGate(root, [
        '--scope',
        'changed',
        '--session',
        'abc123',
        '--reporter',
        'json',
      ], setup: RunSetup(rules: _rules));

      expect(run.err, isEmpty);
      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['compile_error']));
      expect(filesOf(run.result), ['lib/failing.dart not_judged changed']);
      expect(
        messageOf(run.result).text,
        allOf(
          startsWith(
            'assay gate: FAIL - scope: changed files - 0 blocking, 0 advisory, '
            '1 file not judged, 1 changed file\n',
          ),
          contains(
            'the rule `breaks` failed while it judged the file, with `Bad '
            'state: The rule broke.`',
          ),
          contains('the rule `overflows` failed while it judged the file'),
        ),
      );
    });
  });
}
