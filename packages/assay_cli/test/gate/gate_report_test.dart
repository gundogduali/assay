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
      ).input,
    );

    test('is the console form of the result with nothing cut, where the '
        'message is cut to its budget', () {
      expect(outcome.message.text, contains('more in the full report'));

      final rows = RegExp(
        r'^  x \d+:9 +avoid_dynamic$',
        multiLine: true,
      ).allMatches(outcome.fullReport);
      expect(rows, hasLength(400));
      for (final violation in [many.first, many.last]) {
        expect(outcome.fullReport, contains(violation.message));
      }
      expect(
        outcome.fullReport,
        startsWith('assay gate * core * 1 rule * 1 changed file\n'),
      );
      expect(outcome.fullReport, contains('New suppressions  [1]'));
      expect(outcome.fullReport, contains('x FAIL  400 blocking'));
    });

    test('is in the plain form: ASCII characters only and no escape '
        'code', () {
      expect(nonAsciiIn(outcome.fullReport), isEmpty);
      expect(outcome.fullReport, withoutColour(outcome.fullReport));
    });

    test('has its path in the result and in the foot line of the '
        'message', () {
      expect(outcome.reportPath, reportPath);
      expect(outcome.result.gate?.reportPath, reportPath);
      expect(outcome.message.text, endsWith('\nFull report: $reportPath'));
    });
  });

  group('the path of the full report', () {
    test('is under .dart_tool/assay/reports/, and names the scope and '
        'the session', () {
      expect(
        GateReports.pathOf(
          scope: ResultScope.changed,
          session: '0b5c8f6e-6d0f-4f43-9a55-0e7e2b0c6a11',
        ),
        '.dart_tool/assay/reports/'
        'gate-changed-s-0b5c8f6e-6d0f-4f43-9a55-0e7e2b0c6a11.txt',
      );
    });

    test('names the scope alone for a judgement outside a session', () {
      expect(
        GateReports.pathOf(scope: ResultScope.project),
        '.dart_tool/assay/reports/gate-project.txt',
      );
      expect(
        GateReports.pathOf(scope: ResultScope.changed),
        '.dart_tool/assay/reports/gate-changed.txt',
      );
    });

    test('stays in that directory whatever the identifier of the session '
        'is, and is another one for another session', () {
      final paths = {
        for (final session in ['../../outside', '/absolute', 'a/b', 'A', 'a'])
          GateReports.pathOf(scope: ResultScope.changed, session: session),
      };

      expect(paths, hasLength(5));
      for (final path in paths) {
        expect(p.posix.dirname(path), '.dart_tool/assay/reports');
        expect(
          p.posix.basename(path),
          matches(RegExp(r'^gate-changed-[a-z0-9-]+\.txt$')),
        );
      }
    });
  });

  group('the session a report file is the full report of', () {
    test('is told from the name of the file, by the name that stands for '
        'the session in the per-session store, whatever the scope and the '
        'identifier are', () {
      const sessions = [
        'abc123',
        '0b5c8f6e-6d0f-4f43-9a55-0e7e2b0c6a11',
        'A session/with spaces',
        '../../outside',
        'changed',
        'gate-project',
      ];

      for (final session in sessions) {
        for (final scope in ResultScope.values) {
          final path = GateReports.pathOf(scope: scope, session: session);

          expect(
            GateReports.sessionNameIn(p.posix.basename(path)),
            SessionStore.fileNameOf(session),
            reason: path,
          );
        }
      }
    });

    test('is none for the report of a judgement outside a session, and '
        'none for a file the gate does not name so', () {
      const others = [
        'gate-changed-s-a.txt.bak',
        'gate-changed-s-a.md',
        'gate-unknown-s-a.txt',
        'gate-changed-a.txt',
        'gate-changed-s-A.txt',
        'gate-changed-s-.txt',
        'gate-changed-h-abc.txt',
        'gate-changeds-a.txt',
        'changed-s-a.txt',
        's-a.json',
        '',
      ];

      for (final scope in ResultScope.values) {
        final path = GateReports.pathOf(scope: scope);
        expect(GateReports.sessionNameIn(p.posix.basename(path)), isNull);
      }
      for (final other in others) {
        expect(GateReports.sessionNameIn(other), isNull, reason: other);
      }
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
      final path = GateReports.pathOf(
        scope: ResultScope.changed,
        session: 'session-1',
      );
      final outcome = decided(path);

      GateReports(root).write(outcome);

      expect(_filesBelow(root), [
        '.dart_tool/assay/reports/gate-changed-s-session-1.txt',
      ]);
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
        '.dart_tool/assay/sessions/s-session-1.json',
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
