import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_inputs.dart';
import '../support/violations.dart';

/// A project root in a temporary directory, deleted when the test is over.
String _temporaryRoot() {
  final root = Directory.systemTemp.createTempSync('assay_gate_report_');
  addTearDown(() => root.deleteSync(recursive: true));
  return root.resolveSymbolicLinksSync();
}

/// Every file below [root], by its path relative to it, with forward
/// slashes.
List<String> _filesBelow(String root) => [
  for (final entity in Directory(root).listSync(recursive: true))
    if (entity is File)
      p.posix.joinAll(p.split(p.relative(entity.path, from: root))),
]..sort();

void main() {
  group('the full report of the gate', () {
    final many = [
      for (var index = 0; index < 400; index++)
        violationIn(
          'lib/a.dart',
          line: index + 1,
          of: Reported(message: 'The type of `variable_$index` is dynamic.'),
        ),
    ];
    final outcome = decideGate(
      InputParts(
        files: [judged('lib/a.dart')],
        changedFiles: ['lib/a.dart'],
        violations: many,
        newSuppressions: [newSuppressionIn('lib/a.dart')],
        newCoverageIgnores: [newCoverageIgnoreIn('lib/a.dart')],
      ).input,
    );

    test('is the console form of the result with nothing cut', () {
      final report = outcome.fullReport;
      final rows = RegExp(
        r'^\| x  \d+:9 +avoid_dynamic  blocking +\|$',
        multiLine: true,
      ).allMatches(report);
      expect(rows, hasLength(400));
      for (final violation in [many.first, many.last]) {
        expect(report, contains(violation.message));
      }
      expect(report, startsWith('+- assay gate -'));
      expect(rowsOfBox(report, 'New suppressions'), hasLength(4));
      expect(rowsOfBox(report, 'New coverage-ignore comments'), [
        'Line  Comment',
        '--------------------------',
        'lib/a.dart',
        '  30  coverage:ignore-line',
      ]);
      expect(rowsOfBox(report, 'x FAIL').first, startsWith('400 blocking'));
      expect(
        report.trimRight().split('\n').map((line) => line.length),
        everyElement(anyOf(0, 100)),
      );
    });

    test('is in the plain form: ASCII characters only and no escape '
        'code', () {
      expect(nonAsciiIn(outcome.fullReport), isEmpty);
      expect(outcome.fullReport, withoutColour(outcome.fullReport));
    });

    test('has its path in the result', () {
      expect(outcome.reportPath, reportPath);
      expect(outcome.result.gate?.reportPath, reportPath);
    });
  });

  group('the path of the full report', () {
    test('is under .dart_tool/assay/reports/, and names the scope', () {
      expect(
        GateReports.pathOf(scope: ResultScope.project),
        '.dart_tool/assay/reports/gate-project.txt',
      );
      expect(
        GateReports.pathOf(scope: ResultScope.changed),
        '.dart_tool/assay/reports/gate-changed.txt',
      );
    });
  });

  group('writing the full report', () {
    GateOutcome decided(String path, {List<ResultViolation>? violations}) =>
        decideGate(
          GateInput(
            scope: ResultScope.changed,
            analysis: InputParts(
              files: [judged('lib/a.dart')],
              violations: violations ?? [violationIn('lib/a.dart')],
            ).input.analysis,
            changedFiles: const ['lib/a.dart'],
            reportPath: path,
          ),
        );

    test('puts it at its path under .dart_tool/assay/reports/ of the '
        'project, and writes nothing else', () {
      final root = _temporaryRoot();
      final path = GateReports.pathOf(scope: ResultScope.changed);
      final outcome = decided(path);

      GateReports(root).write(outcome);

      expect(_filesBelow(root), ['.dart_tool/assay/reports/gate-changed.txt']);
      expect(
        File(p.join(root, p.joinAll(p.posix.split(path)))).readAsStringSync(),
        outcome.fullReport,
      );
    });

    test('adds what the caller has to add to the report, such as the '
        'timings of a run', () {
      final root = _temporaryRoot();
      final path = GateReports.pathOf(scope: ResultScope.project);
      final outcome = decided(path);

      GateReports(root).write(outcome, closing: 'Timings: 3.2 s\n');

      expect(
        File(p.join(root, p.joinAll(p.posix.split(path)))).readAsStringSync(),
        '${outcome.fullReport}\nTimings: 3.2 s\n',
      );
    });

    test('replaces the report of the gate run before', () {
      final root = _temporaryRoot();
      final path = GateReports.pathOf(scope: ResultScope.changed);
      final reports = GateReports(root)..write(decided(path));

      final fixed = decided(path, violations: const []);
      reports.write(fixed);

      expect(_filesBelow(root), [path]);
      expect(
        File(p.join(root, p.joinAll(p.posix.split(path)))).readAsStringSync(),
        fixed.fullReport,
      );
    });

    test('refuses a path that is not under .dart_tool/assay/reports/, and '
        'writes nothing', () {
      final root = _temporaryRoot();

      for (final path in [
        'report.txt',
        'lib/a.dart',
        '.dart_tool/assay/reports/../../../lib/a.dart',
        '.dart_tool/assay/mark.json',
        p.join(root, 'report.txt'),
      ]) {
        expect(
          () => GateReports(root).write(decided(path)),
          throwsArgumentError,
          reason: path,
        );
      }
      expect(_filesBelow(root), isEmpty);
    });
  });
}
