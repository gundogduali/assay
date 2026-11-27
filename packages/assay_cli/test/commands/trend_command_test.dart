/// `trend <file or directory…>`: the snapshots it reads from files and
/// directories, what it refuses, its reporters and its exit codes. The
/// records are written by hand in temporary directories that hold no
/// project, and by `gate --snapshot` and `metrics --snapshot` in a
/// throwaway repository.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/snapshots.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

/// Writes [text] to the file [name] in [directory], with the directories
/// it is in.
void _put(String directory, String name, String text) =>
    writeFile(directory, name, text);

/// [record] as the text of a file of the name `.json`: one record.
String _one(Map<String, Object?> record) => linesOf([record]);

void main() {
  group('trend', () {
    test('reads the .json and .jsonl files of a directory and the files '
        'named, in a directory that holds no project, and passes by and '
        'counts a file of a directory that holds no snapshot', () async {
      final root = temporaryDirectory();
      _put(root, 'snapshots/1-gate.json', _one(gateRecord('1a1a1a1', 1)));
      _put(root, 'snapshots/1-metrics.json', _one(metricsRecord('1a1a1a1', 1)));
      _put(root, 'snapshots/result.json', '{"schema": "assay.result/3"}\n');
      _put(root, 'snapshots/README.md', '# Snapshots\n');
      _put(root, 'snapshots/below/3-gate.json', _one(gateRecord('3c3c3c3', 3)));
      _put(
        root,
        'all.jsonl',
        linesOf([
          gateRecord('2b2b2b2', 2, {
            'baseline': {'size': 60},
          }),
          gateRecord('4d4d4d4', 4),
          metricsRecord('4d4d4d4', 4),
        ]),
      );

      final run = await runProgram(root, [
        'trend',
        'snapshots',
        'all.jsonl',
        'snapshots/1-gate.json',
      ]);

      expect(run.exitCode, 0, reason: run.err);
      expect(run.err, isEmpty);
      expect(rowsOfBox(run.out, 'assay trend'), [
        'Package    gift_list',
        'Branch     main',
        'Points     3 from 2026-11-01 to 2026-11-04',
        'Snapshots  5',
        'Skipped    1 file',
      ]);
      expect(
        rowsOfBox(run.out, 'Events'),
        contains(
          startsWith('2026-11-02  2b2b2b2  The baseline grew by 8 entries'),
        ),
      );
      expect(run.out, isNot(contains('3c3c3c3')));
    });

    test('writes the console form to a file in the plain form, beside the '
        'one on standard output', () async {
      final root = temporaryDirectory();
      _put(root, 'gate.json', _one(gateRecord('1a1a1a1', 1)));

      final run = await runProgram(root, [
        'trend',
        'gate.json',
        '--color',
        'always',
        '--reporter',
        'console',
        '--reporter',
        'console:build/trend.txt',
      ]);

      expect(run.exitCode, 0, reason: run.err);
      final written = File(p.join(root, 'build', 'trend.txt'));
      expect(written.readAsStringSync(), startsWith('+- assay trend ---'));
      expect(
        rowsOfBox(written.readAsStringSync(), 'assay trend').first,
        'Package    gift_list',
      );
      expect(run.out, startsWith('\x1B[2m╭─\x1B[0m \x1B[1massay trend\x1B[0m'));
    });

    test('ends with 3 where a report file cannot be written, after the '
        'other reports', () async {
      final root = temporaryDirectory();
      _put(root, 'gate.json', _one(gateRecord('1a1a1a1', 1)));
      _put(root, 'blocked', 'a file, where a directory would have to be\n');

      final run = await runProgram(root, [
        'trend',
        'gate.json',
        '--reporter',
        'console:blocked/trend.txt',
        '--reporter',
        'console',
      ]);

      expect(run.exitCode, 3);
      expect(
        run.err,
        contains('assay could not write the report to `blocked/trend.txt`'),
      );
      expect(rowsOfBox(run.out, 'assay trend').first, 'Package    gift_list');
    });

    test('is a usage error with no path, a path that names nothing, or no '
        'snapshot found', () async {
      final root = temporaryDirectory();
      _put(root, 'empty/result.json', '{"schema": "assay.result/3"}\n');

      final none = await runProgram(root, ['trend']);
      final missing = await runProgram(root, ['trend', 'nowhere']);
      final empty = await runProgram(root, ['trend', 'empty']);

      expect(none.exitCode, 2);
      expect(none.err, contains('`trend` takes the snapshots to read'));
      expect(missing.exitCode, 2);
      expect(
        missing.err,
        contains('There is no file or directory `nowhere` to read snapshots'),
      );
      expect(empty.exitCode, 2);
      expect(
        empty.err,
        contains(
          'assay found no snapshot in `empty`. It passed by 1 file that '
          'holds none.',
        ),
      );
      expect('${none.out}${missing.out}${empty.out}', isEmpty);
    });

    test('is a usage error with the reason where no snapshot is left to '
        'show: a file named alone that holds none, or a directory whose one '
        'record is of a newer version, naming the file as it was '
        'given', () async {
      final root = temporaryDirectory();
      _put(root, 'result.json', '{"schema": "assay.result/3"}\n');
      _put(
        root,
        'later/2-gate.json',
        _one({...gateRecord('2b2b2b2', 2), 'schema': 'assay.snapshot/2'}),
      );

      final named = await runProgram(root, ['trend', 'result.json']);
      final newer = await runProgram(root, ['trend', 'later']);

      expect(named.exitCode, 2);
      expect(
        named.err,
        contains('The file `result.json` holds no snapshot that this version'),
      );
      expect(newer.exitCode, 2);
      expect(
        newer.err,
        contains(
          'The file `${p.join('later', '2-gate.json')}` holds no snapshot '
          'that this version of assay reads: it is of `assay.snapshot/2`, a '
          'newer version',
        ),
      );
      expect('${named.out}${newer.out}', isEmpty);
    });

    test('passes by and counts, beside the records it reads, a record of a '
        'newer version, one that lacks a field and a line that is no '
        'record, also the first, naming the file of each it does not '
        'read', () async {
      final root = temporaryDirectory();
      _put(root, 'snapshots/1-gate.json', _one(gateRecord('1a1a1a1', 1)));
      _put(
        root,
        'snapshots/2-gate.json',
        _one({...gateRecord('2b2b2b2', 2), 'schema': 'assay.snapshot/2'}),
      );
      _put(
        root,
        'lacking.jsonl',
        'a line\n${_one(gateRecord('3c3c3c3', 3))}'
            '{"schema": "assay.snapshot/1"}\n',
      );

      final run = await runProgram(root, [
        'trend',
        'snapshots',
        'lacking.jsonl',
      ]);

      expect(run.exitCode, 0, reason: run.err);
      expect(rowsOfBox(run.out, 'assay trend'), [
        'Package    gift_list',
        'Branch     main',
        'Points     2 from 2026-11-01 to 2026-11-03',
        'Snapshots  2',
        'Passed by  3 records',
      ]);
      expect(titlesIn(run.out).skip(1).first, 'Passed by');
      expect(rowsOfBox(run.out, 'Passed by'), [
        '1 snapshot of a newer version (`assay.snapshot/2`), which a later '
            'version of assay reads',
        'Line 1 of the file `lacking.jsonl` holds no snapshot that this '
            'version of assay reads: it is not',
        '  JSON.',
        'Line 3 of the file `lacking.jsonl` holds no snapshot that this '
            'version of assay reads: the field',
        '  `command` is missing or is not one of gate, metrics.',
      ]);
    });

    test('shows the package of the latest snapshot and passes by and counts '
        'those of another package, as of a package that was '
        'renamed', () async {
      final root = temporaryDirectory();
      _put(root, 'a.json', _one(gateRecord('1a1a1a1', 1)));
      _put(root, 'c.json', _one(gateRecord('3c3c3c3', 3)));
      _put(
        root,
        'b.json',
        _one(gateRecord('2b2b2b2', 2, {'package': 'gift_list_app'})),
      );

      final run = await runProgram(root, [
        'trend',
        'a.json',
        'b.json',
        'c.json',
      ]);

      expect(run.exitCode, 0, reason: run.err);
      expect(rowsOfBox(run.out, 'assay trend'), [
        'Package    gift_list',
        'Branch     main',
        'Points     2 from 2026-11-01 to 2026-11-03',
        'Snapshots  2',
        'Passed by  1 record',
      ]);
      expect(rowsOfBox(run.out, 'Passed by'), [
        '1 snapshot of the package `gift_list_app`',
      ]);
    });

    test('never opens a named pipe: one named is refused, one in a '
        'directory is passed by', () async {
      final root = temporaryDirectory();
      _put(root, 'snapshots/1-gate.json', _one(gateRecord('1a1a1a1', 1)));
      final pipe = p.join(root, 'snapshots', 'pipe.json');
      expect(Process.runSync('mkfifo', [pipe]).exitCode, 0);

      final named = await runProgram(root, ['trend', 'snapshots/pipe.json']);
      final inDirectory = await runProgram(root, ['trend', 'snapshots']);

      expect(named.exitCode, 2);
      expect(named.err, contains('is no regular file and no directory'));
      expect(inDirectory.exitCode, 0, reason: inDirectory.err);
      expect(rowsOfBox(inDirectory.out, 'assay trend').skip(3), [
        'Snapshots  1',
        'Skipped    1 file',
      ]);
    }, testOn: '!windows');

    test('writes the page in HTML to a file beside the console form on '
        'standard output, and to standard output alone', () async {
      final root = temporaryDirectory();
      _put(root, 'gate.json', _one(gateRecord('1a1a1a1', 1)));
      _put(
        root,
        'more.jsonl',
        linesOf([
          gateRecord('2b2b2b2', 2, {
            'baseline': {'size': 60},
          }),
          metricsRecord('2b2b2b2', 2),
        ]),
      );

      final run = await runProgram(root, [
        'trend',
        'gate.json',
        'more.jsonl',
        '--reporter',
        'console',
        '--reporter',
        'html:build/trend.html',
      ]);
      final alone = await runProgram(root, [
        'trend',
        'gate.json',
        '--reporter',
        'html',
      ]);

      expect(run.exitCode, 0, reason: run.err);
      expect(rowsOfBox(run.out, 'assay trend').take(2), [
        'Package    gift_list',
        'Branch     main',
      ]);
      final page = File(p.join(root, 'build', 'trend.html')).readAsStringSync();
      expect(page, startsWith('<!DOCTYPE html>\n'));
      expect(page, contains('<title>assay trend: gift_list</title>'));
      expect(page, contains('The baseline grew by 8 entries: 52 → 60.'));
      expect(page, isNot(contains('<script')));
      expect(alone.exitCode, 0, reason: alone.err);
      expect(alone.out, startsWith('<!DOCTYPE html>\n'));
      expect(alone.out, contains('One point: nothing to compare.'));
    });

    test('takes the reporters console and html, and says so in its '
        'help', () async {
      final root = temporaryDirectory();
      _put(root, 'gate.json', _one(gateRecord('1a1a1a1', 1)));

      final json = await runProgram(root, [
        'trend',
        'gate.json',
        '--reporter',
        'json',
      ]);
      final twice = await runProgram(root, [
        'trend',
        'gate.json',
        '--reporter',
        'html',
        '--reporter',
        'html',
      ]);
      final help = await runProgram(root, ['trend', '--help']);

      expect(json.exitCode, 2);
      expect(
        json.err,
        contains(
          '`trend` does not write with the reporter `json`. Its reporters '
          'are: console, html.',
        ),
      );
      expect(twice.exitCode, 2);
      expect(twice.out, isEmpty);
      expect(help.exitCode, 0);
      expect(help.out, contains('assay trend <file or directory…>'));
      expect(
        help.out.replaceAll(RegExp(r'\s+'), ' '),
        contains(
          'The reporters are: console, html. Standard output takes one html '
          'report at most, which is one document.',
        ),
      );
    });
  });

  group('trend, of the snapshots that gate and metrics wrote', () {
    test('makes a point of the two records of each commit, and says that '
        'the gate passed where it failed', () async {
      final snapshots = temporaryDirectory();
      final repository = ThrowawayRepository.at(
        await temporaryProject({
          ...publishablePackage,
          'analysis_options.yaml': adoptsCore,
          'lib/a.dart': assertion,
        }),
      );
      final first = repository.commit('Add the length');
      Future<void> record(int day) async {
        for (final command in ['gate', 'metrics']) {
          final run = await runProgram(repository.root, [
            command,
            '--snapshot',
            '$snapshots/',
          ], setup: RunSetup(now: DateTime.utc(2026, 11, day, 10)));
          expect(run.exitCode, lessThan(2), reason: run.err);
        }
      }

      await record(1);
      repository.write('lib/a.dart', assertionFixed);
      final second = repository.commit('Mind the null');
      await record(2);

      final run = await runProgram(temporaryDirectory(), ['trend', snapshots]);

      expect(run.exitCode, 0, reason: run.err);
      expect(Directory(snapshots).listSync(), hasLength(4));
      expect(rowsOfBox(run.out, 'assay trend').take(4), [
        'Package    temporary_project',
        'Branch     main',
        startsWith('Points     2 from '),
        'Snapshots  4',
      ]);
      final rows = [
        for (final row in rowsOfBox(run.out, 'Points'))
          if (RegExp(r'^\d{4}-\d\d-\d\d  [0-9a-f]{7}  ').hasMatch(row))
            row.split(RegExp(' +')).sublist(1, 4),
      ];
      expect(rows, [
        [first.substring(0, 7), 'fail', '1'],
        [second.substring(0, 7), 'pass', '0'],
      ]);
      expect(
        run.out,
        contains('The gate passed; it failed at ${first.substring(0, 7)}.'),
      );
      expect(run.out, contains('Mean cognitive complexity'));
    });
  });
}
