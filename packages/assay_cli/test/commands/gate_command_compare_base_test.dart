/// `gate --compare-with` on a change since a commit: the point it compares
/// with is that of the change's base where the snapshots hold one, so that
/// what the target branch did after the branch left it is not counted as
/// the change's own. assay's own engine judges for real and the standard
/// analysis command is recorded; the records are written by hand, and the
/// repository is a throwaway one outside the project.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/gate_runs.dart';
import '../support/markdown_tables.dart';
import '../support/snapshots.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

/// The record of the gate at [commit] on [day] of November 2026 for the
/// temporary project, whose line coverage was [covered] lines of 1,000.
Map<String, Object?> _record(String commit, int day, {required int covered}) =>
    gateRecord(commit, day, {
      'package': 'temporary_project',
      'versions': {'assay': assayVersion, 'assayLints': assayVersion},
      'coverage': {'coverableLines': 1000, 'coveredLines': covered},
    });

/// A repository of a temporary project under the core preset whose first
/// commit, the base of the change, is followed by a change of `lib/a.dart`
/// that is not committed, with a coverage report of a third of its lines.
Future<ThrowawayRepository> _changed() async {
  final repository = ThrowawayRepository.at(
    await temporaryProject({
      ...publishablePackage,
      '.gitignore': '.dart_tool/\ncoverage/\n',
      'analysis_options.yaml': adoptsCore,
      'lib/a.dart': assertionFixed,
    }),
  )..commit();
  return repository
    ..write('lib/a.dart', 'int a = 1;\nint b = 2;\nint c = 3;\n')
    ..write(
      'coverage/lcov.info',
      'SF:lib/a.dart\nDA:1,1\nDA:2,0\nDA:3,0\nend_of_record\n',
    );
}

/// The run of the gate on the change in [repository] since [base],
/// compared with the snapshots in the directory [snapshots].
Future<GateRunOutcome> _compared(
  ThrowawayRepository repository, {
  required String base,
  required String snapshots,
}) => runGate(repository.root, [
  '--scope',
  'changed',
  '--base',
  base,
  '--coverage',
  'coverage/lcov.info',
  '--compare-with',
  snapshots,
  '--reporter',
  'markdown',
]);

void main() {
  group('gate --compare-with on a change since a commit', () {
    test('compares with the point of the base where the snapshots hold one, '
        'not with a later point of the target branch', () async {
      final repository = await _changed();
      final base = repository.currentCommit;
      final snapshots = temporaryDirectory();
      writeFile(
        snapshots,
        '1-gate.json',
        linesOf([_record(base, 18, covered: 400)]),
      );
      writeFile(
        snapshots,
        '2-gate.json',
        linesOf([_record('1eaa30c', 20, covered: 285)]),
      );

      final run = await _compared(repository, base: base, snapshots: snapshots);

      expect(run.exitCode, lessThan(2), reason: run.err);
      expect(
        run.out,
        contains('\n### Since main (${base.substring(0, 7)}, 2026-11-18)\n'),
      );
      expect(
        [
          for (final table in tablesOf(run.out))
            for (final row in table)
              if (row.first == 'Line coverage') row,
        ],
        [
          ['Line coverage', '40.0%', '33.3%', '-6.7 points'],
        ],
      );
    });

    test('compares with the latest point where the snapshots hold none of '
        'the base, and says so in the heading', () async {
      final repository = await _changed();
      final snapshots = temporaryDirectory();
      writeFile(
        snapshots,
        'latest.json',
        linesOf([_record('1eaa30c', 20, covered: 285)]),
      );

      final run = await _compared(
        repository,
        base: repository.currentCommit,
        snapshots: p.join(snapshots, 'latest.json'),
      );

      expect(run.exitCode, lessThan(2), reason: run.err);
      expect(
        run.out,
        contains(
          '\n### Since main (1eaa30c, 2026-11-20), the latest snapshot, not '
          "of this change's base\n",
        ),
      );
    });
  });
}
