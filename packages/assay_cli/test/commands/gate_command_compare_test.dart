/// `gate --compare-with <file or directory>`: the block of the Markdown
/// summary that says how the project moved since the snapshots named, what
/// the gate does where none is there and where they cannot be read, and the
/// other reports, which stay as they are. assay's own engine judges for real
/// and the standard analysis command is recorded; the records are written by
/// hand, each project is a temporary one on disk and each repository a
/// throwaway one outside the project.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/gate_runs.dart';
import '../support/markdown_tables.dart';
import '../support/snapshots.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

/// The record of the gate at [commit] on [day] of November 2026 for the
/// temporary project, taken with this program's versions, with [changes]
/// laid over it: a passed gate with 12 blocking and 43 advisory violations,
/// 15 suppressions, a baseline of 52 entries, 72.3% line coverage and 2.6%
/// duplicated code, under strict.
Map<String, Object?> _record(
  String commit,
  int day, [
  Map<String, Object?> changes = const {},
]) => laidOver(
  gateRecord(commit, day, {
    'package': 'temporary_project',
    'versions': {'assay': assayVersion, 'assayLints': assayVersion},
  }),
  changes,
);

/// Writes [records] to the file at [path] in [root], one a line.
void _put(String root, String path, List<Map<String, Object?>> records) =>
    writeFile(root, path, linesOf(records));

/// A temporary project under the core preset with [code] in `lib/a.dart`.
Future<String> _project([String code = assertion]) => temporaryProject({
  ...publishablePackage,
  '.gitignore': '.dart_tool/\ncoverage/\nsnapshots/\n',
  'analysis_options.yaml': adoptsCore,
  'lib/a.dart': code,
});

/// The table of the comparison in [summary], a Markdown summary, its
/// heading first, or `null` where it has none.
List<List<String>>? _measuresIn(String summary) => [
  for (final table in tablesOf(summary))
    if (table.first.first == 'Measure') table,
].firstOrNull;

void main() {
  group('gate --compare-with', () {
    test('in the project judgement says in the Markdown summary how the '
        'project moved since the record named: each measure both hold, the '
        'counts of the violations among them, and the events', () async {
      final root = await _project();
      _put(root, 'snapshots/main.json', [_record('3f1c2ab', 20)]);

      final run = await runGate(root, [
        '--compare-with',
        'snapshots/main.json',
        '--reporter',
        'markdown',
      ]);

      expect(run.exitCode, 1, reason: run.err);
      expect(run.out, contains('\n### Since main (3f1c2ab, 2026-11-20)\n'));
      expect(_measuresIn(run.out), [
        ['Measure', 'Then', 'Now', 'Change'],
        ['Blocking violations', '12', '1', '-11'],
        ['Advisory violations', '43', '0', '-43'],
        ['Entries in the baseline', '52', '0', '-52'],
        ['Suppressions', '15', '0', '-15'],
      ]);
      expect(run.out, contains('\n- The preset changed: strict → core.\n'));
      expect(
        run.out,
        contains(
          '\n- The gate failed (blocking_violation); it passed at '
          '3f1c2ab.\n',
        ),
      );
    });

    test('on a change compares the measures of the whole project alone: the '
        'baseline and the line coverage overall, and no counts of the '
        'violations of the changed files and no verdict of theirs', () async {
      final repository = ThrowawayRepository.at(await _project(assertionFixed))
        ..commit()
        ..write('lib/a.dart', assertion)
        ..write('coverage/lcov.info', 'SF:lib/a.dart\nDA:1,1\nend_of_record\n');
      final records = temporaryDirectory();
      _put(records, 'main.json', [_record('3f1c2ab', 20)]);

      final run = await runGate(repository.root, [
        '--scope',
        'changed',
        '--coverage',
        'coverage/lcov.info',
        '--compare-with',
        p.join(records, 'main.json'),
        '--reporter',
        'markdown',
      ]);

      expect(run.exitCode, 1, reason: run.err);
      expect(_measuresIn(run.out), [
        ['Measure', 'Then', 'Now', 'Change'],
        ['Entries in the baseline', '52', '0', '-52'],
        ['Line coverage', '72.3%', '100.0%', '+27.7 points'],
      ]);
      expect(run.out, isNot(contains('The gate failed')));
    });

    test('compares with the latest point of a directory, as a trend makes '
        'its points, and passes by a file there that holds none', () async {
      final root = await _project();
      _put(root, 'snapshots/1-gate.json', [_record('1a1a1a1', 18)]);
      _put(root, 'snapshots/2-gate.json', [_record('3f1c2ab', 20)]);
      writeFile(
        root,
        'snapshots/result.json',
        '{"schema": "assay.result/3"}\n',
      );

      final run = await runGate(root, [
        '--compare-with',
        'snapshots',
        '--reporter',
        'markdown',
      ]);

      expect(run.exitCode, 1, reason: run.err);
      expect(run.out, contains('\n### Since main (3f1c2ab, 2026-11-20)\n'));
    });

    test('beside --snapshot to the same directory compares with what was '
        'there before the run, never with the run itself', () async {
      final root = await _project();
      _put(root, 'snapshots/1-gate.json', [_record('3f1c2ab', 20)]);

      final run = await runGate(root, [
        '--compare-with',
        'snapshots/',
        '--snapshot',
        'snapshots/',
        '--reporter',
        'markdown',
      ]);

      expect(run.exitCode, 1, reason: run.err);
      expect(run.out, contains('\n### Since main (3f1c2ab, 2026-11-20)\n'));
      expect(Directory(p.join(root, 'snapshots')).listSync(), hasLength(2));
    });

    for (final (what, place) in [
      ('a path that names nothing', 'snapshots/'),
      ('a directory that holds no snapshot', 'empty'),
    ]) {
      test('notes $what on standard error and in the summary, which has no '
          'block of the comparison, and judges as without it', () async {
        final root = await _project(assertionFixed);
        Directory(p.join(root, 'empty')).createSync();

        final run = await runGate(root, [
          '--compare-with',
          place,
          '--reporter',
          'markdown',
        ]);

        expect(run.exitCode, 0, reason: run.err);
        expect(
          run.err,
          contains('No earlier snapshot was found at `$place`.\n'),
        );
        expect(
          run.out,
          contains('\n- No earlier snapshot was found at `$place`.\n'),
        );
        expect(run.out, isNot(contains('### Since')));
      });
    }

    for (final (what, text, said) in [
      (
        'holds a record of a newer version',
        linesOf([
          _record('3f1c2ab', 20, {'schema': 'assay.snapshot/2'}),
        ]),
        'It passed by 1 snapshot of a newer version (`assay.snapshot/2`), '
            'which a later version of assay reads.',
      ),
      (
        'cannot be read as a record',
        'a record\n',
        'It passed by 1 record that this version of assay does not read.',
      ),
      (
        'holds the snapshots of another package alone, as before a pull '
            'request that renames the package',
        linesOf([
          _record('3f1c2ab', 20, {'package': 'gift_list'}),
        ]),
        'It passed by 1 snapshot of the package `gift_list`.',
      ),
    ]) {
      test('notes, where the file named $what, that no earlier snapshot was '
          'found and what it passed by, and judges and exits as without '
          'it', () async {
        final root = await _project();
        writeFile(root, 'snapshots/main.json', text);

        final run = await runGate(root, [
          '--compare-with',
          'snapshots/main.json',
          '--reporter',
          'markdown',
        ]);
        final plain = await runGate(root, ['--reporter', 'markdown']);

        expect(run.exitCode, plain.exitCode, reason: run.err);
        expect(run.exitCode, 1);
        expect(
          run.err,
          contains(
            'No earlier snapshot was found at `snapshots/main.json`. $said\n',
          ),
        );
        expect(
          run.out,
          contains(
            '\n- No earlier snapshot was found at `snapshots/main.json`. '
            '$said\n',
          ),
        );
        expect(run.out, isNot(contains('### Since')));
      });
    }

    test('notes a named pipe, which it never opens, with why, and judges and '
        'exits as without it', () async {
      final root = await _project();
      Directory(p.join(root, 'snapshots')).createSync();
      final pipe = p.join(root, 'snapshots', 'pipe.json');
      expect(Process.runSync('mkfifo', [pipe]).exitCode, 0);

      final run = await runGate(root, [
        '--compare-with',
        'snapshots/pipe.json',
        '--reporter',
        'markdown',
      ]);

      expect(run.exitCode, 1, reason: run.err);
      expect(
        run.err,
        contains(
          'No earlier snapshot was found at `snapshots/pipe.json`. '
          '`snapshots/pipe.json` is no regular file and no directory',
        ),
      );
      expect(
        run.out,
        contains(
          '- No earlier snapshot was found at `snapshots/pipe.json`. '
          r'\`snapshots/pipe.json\` is no regular file and no directory',
        ),
      );
    }, testOn: '!windows');

    test('compares with the snapshots of the project alone, and passes by '
        'those of another package and of a newer version in the same '
        'store', () async {
      final root = await _project();
      _put(root, 'snapshots/1-gate.json', [_record('1a1a1a1', 18)]);
      _put(root, 'snapshots/2-gate.json', [
        _record('2b2b2b2', 21, {'package': 'gift_list'}),
      ]);
      _put(root, 'snapshots/3-gate.json', [
        _record('3c3c3c3', 22, {'schema': 'assay.snapshot/2'}),
      ]);
      writeFile(root, 'snapshots/4-gate.json', 'a record\n');

      final run = await runGate(root, [
        '--compare-with',
        'snapshots',
        '--reporter',
        'markdown',
      ]);

      expect(run.exitCode, 1, reason: run.err);
      expect(run.out, contains('\n### Since main (1a1a1a1, 2026-11-18)\n'));
      expect(run.err, isNot(contains('No earlier snapshot')));
    });

    test('is a usage error where it is given no path, and judges '
        'nothing', () async {
      final root = await _project();

      final run = await runGate(root, ['--compare-with=']);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(run.err, contains('`--compare-with` takes the snapshots'));
    });

    for (final reporter in ['json', 'console']) {
      test('leaves the $reporter report as it is without it', () async {
        final root = await _project();
        _put(root, 'snapshots/main.json', [_record('3f1c2ab', 20)]);

        final compared = await runGate(root, [
          '--compare-with',
          'snapshots/main.json',
          '--reporter',
          reporter,
        ]);
        final plain = await runGate(root, ['--reporter', reporter]);

        expect(compared.exitCode, plain.exitCode);
        expect(compared.out, plain.out);
        expect(compared.out, isNot(contains('3f1c2ab')));
      });
    }
  });
}
