/// The command `gate --scope changed --since <mark file> --changes <file>`:
/// in a project that is in no repository, the change under judgement is
/// the one a list of changes names, since a mark that `assay mark` wrote.
/// Assay's own engine runs for real and the standard analysis command is
/// recorded. Each project is a throwaway one in a temporary directory
/// outside any repository.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _mark = '.dart_tool/assay/mark.json';

const _list = '.dart_tool/assay/changes.json';

const List<String> _sinceTheMark = [
  '--scope',
  'changed',
  '--reporter',
  'json',
  '--since',
  _mark,
  '--changes',
  _list,
];

/// A file with a suppression of the violation it holds.
const _suppressed =
    '// ignore: avoid_non_null_assertion\n'
    'int lengthOf(String? text) => text!.length;\n';

/// A project in no repository that adopts the core preset, with a
/// blocking violation of a rule of assay in `lib/untouched.dart` and none
/// in `lib/changing.dart` and `lib/clean.dart`, with [files] added or in
/// place of those. Its mark is taken.
Future<String> _markedProject([Map<String, String> files = const {}]) async {
  final root = await temporaryProject({
    ...publishablePackage,
    'analysis_options.yaml': adoptsCore,
    'lib/changing.dart': assertionFixed,
    'lib/untouched.dart': assertion,
    'lib/clean.dart': 'int one() => 1;\n',
    ...files,
  });
  await _markIn(root);
  return root;
}

/// Runs `assay mark --out` [_mark] in the project at [root].
Future<void> _markIn(String root) async {
  final run = await runProgram(root, ['mark', '--out', _mark]);
  expect(run.err, isEmpty);
  expect(run.exitCode, 0);
}

/// Writes [text] to the file at [path] of the project at [root], a path
/// relative to the root with forward slashes.
void _write(String root, String path, String text) {
  final file = File(p.joinAll([root, ...p.posix.split(path)]));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(text);
}

/// Writes the list of changes of the project at [root]: [changed] files,
/// each with its before-state as the list gives it, and [deleted] ones.
void _listIn(
  String root, {
  Map<String, Map<String, Object?>> changed = const {},
  List<String> deleted = const [],
}) => _write(
  root,
  _list,
  jsonEncode({
    'changed': [
      for (final MapEntry(key: path, value: before) in changed.entries)
        {'path': path, 'before': before},
    ],
    'deleted': deleted,
  }),
);

/// The files of [result] that hold a new suppression, each once.
Set<String> _withNewSuppressions(Map<String, Object?>? result) => {
  for (final suppression in jsonObjects(result?['suppressions']))
    if (suppression['new'] == true) jsonText(suppression['file']),
};

/// Expects [run] to be a usage error that says [what], and to have
/// written no result.
void _expectUsageError(GateRunOutcome run, String what) {
  expect(run.exitCode, 2);
  expect(run.out, isEmpty);
  expect(unbroken(run.err), contains(what));
}

void main() {
  group('gate --scope changed --since <mark> --changes <file>,', () {
    test('fails on a blocking violation in a new file the list names, '
        'and judges no file it does not name', () async {
      final root = await _markedProject();
      _write(root, 'lib/added.dart', assertion);
      _listIn(
        root,
        changed: {
          'lib/added.dart': {'absent': true},
        },
      );

      final run = await runGate(root, _sinceTheMark);

      expect(run.err, isEmpty);
      expect(run.exitCode, 1);
      expect(run.result?['failedBecause'], ['blocking_violation']);
      expect(filesOf(run.result), ['lib/added.dart judged changed']);
    });

    test('passes on a changed file whose change adds no violation, and '
        'says where the change comes from', () async {
      final root = await _markedProject();
      _write(root, 'lib/clean.dart', 'int two() => 2;\n');
      _listIn(
        root,
        changed: {
          'lib/clean.dart': {'text': 'int one() => 1;\n'},
        },
      );

      final run = await runGate(root, _sinceTheMark);
      final console = await runGate(
        root,
        _sinceTheMark.where((argument) => argument != 'json').toList()
          ..remove('--reporter'),
      );

      expect(run.exitCode, 0);
      expect(filesOf(run.result), ['lib/clean.dart judged changed']);
      expect(
        unbroken(console.out),
        contains(
          'from the list of changes at `$_list`, since the mark at '
          '`$_mark`, as the project is in no git repository',
        ),
      );
    });

    test('warns where there is a `.git` that git has nothing to say of, as '
        'the list does not hold what a shell command wrote', () async {
      final root = await _markedProject();
      // A `.git` that is no repository: git looks past it and finds none.
      Directory(p.join(root, '.git')).createSync();
      _write(root, 'lib/clean.dart', 'int two() => 2;\n');
      _listIn(
        root,
        changed: {
          'lib/clean.dart': {'text': 'int one() => 1;\n'},
        },
      );

      final run = await runGate(root, _sinceTheMark);

      expect(run.exitCode, 0);
      expect(run.result?['warnings'], [
        allOf(
          startsWith(
            'warning: there is a `.git` at `${p.join(root, '.git')}`, but '
            'git has nothing to say about this project, so the changed '
            'files are taken from the list of changes at `$_list`',
          ),
          endsWith('Run `git status` in the project to see why.'),
        ),
      ]);
      expect(unbroken(run.err), contains('there is a `.git` at'));
    });

    test('finds a new suppression through what the file was before: none '
        'where it held the suppression before, by its text or by a file, '
        'and one where it did not or where that is not known', () async {
      final root = await _markedProject({
        'lib/kept.dart': _suppressed,
        'lib/kept_by_file.dart': _suppressed,
        'before/kept_by_file.dart': _suppressed,
      });
      for (final path in ['added', 'unknown', 'kept', 'kept_by_file']) {
        _write(root, 'lib/$path.dart', '${_suppressed}int more() => 1;\n');
      }
      _listIn(
        root,
        changed: {
          'lib/added.dart': {'text': assertion},
          'lib/unknown.dart': {'unknown': true},
          'lib/kept.dart': {'text': _suppressed},
          'lib/kept_by_file.dart': {'file': 'before/kept_by_file.dart'},
        },
      );

      final run = await runGate(root, _sinceTheMark);

      expect(run.err, isEmpty);
      expect(filesOf(run.result).where((file) => file.endsWith('changed')), [
        'lib/added.dart judged changed',
        'lib/kept.dart judged changed',
        'lib/kept_by_file.dart judged changed',
        'lib/unknown.dart judged changed',
      ]);
      expect(_withNewSuppressions(run.result), {
        'lib/added.dart',
        'lib/unknown.dart',
      });
    });

    test('accounts for a deleted file, and for a listed changed file that '
        'is gone, as deleted', () async {
      final root = await _markedProject({
        'lib/leaving.dart': 'int two() => 2;\n',
      });
      File(p.join(root, 'lib', 'leaving.dart')).deleteSync();
      _write(root, 'lib/clean.dart', 'int three() => 3;\n');
      _listIn(
        root,
        changed: {
          'lib/clean.dart': {'text': 'int one() => 1;\n'},
          'lib/never_written.dart': {'absent': true},
        },
        deleted: ['lib/leaving.dart'],
      );

      final run = await runGate(
        root,
        _sinceTheMark.where((argument) => argument != 'json').toList()
          ..remove('--reporter'),
      );

      expect(run.exitCode, 0);
      expect(
        unbroken(run.out),
        contains(
          '1 changed file, 1 judged: the Dart files that the configuration '
          'does not exclude. The other files of the change: 2 that the '
          'change deleted.',
        ),
      );
    });

    test('takes the baseline before the change from the mark: an entry '
        'added since is growth', () async {
      final root = await _markedProject();
      final added = await runProgram(root, ['baseline', 'update', '--add']);
      expect(added.exitCode, 0);
      await _markIn(root);
      _listIn(root);

      final unchanged = await runGate(root, _sinceTheMark);
      _addEntryByHand(root);
      _listIn(
        root,
        changed: {
          Baseline.fileName: {'unknown': true},
        },
      );
      final grown = await runGate(root, _sinceTheMark);

      expect(unchanged.exitCode, 0);
      expect(unchanged.result?['failedBecause'], isEmpty);
      expect(grown.exitCode, 1);
      expect(grown.result?['failedBecause'], ['baseline_growth']);
    });
  });

  group('gate --since <mark> --changes <file>, where the mark was taken in '
      'no repository and the project is in one now,', () {
    test('judges the change the list names, as git has no commit that '
        'stands for the mark, and says so in its notes and warns', () async {
      final root = await _markedProject({'.gitignore': '.dart_tool/\n'});
      ThrowawayRepository.at(root).commit();
      _write(root, 'lib/added.dart', assertion);
      _listIn(
        root,
        changed: {
          'lib/added.dart': {'absent': true},
        },
      );

      final run = await runGate(root, _sinceTheMark);

      expect(run.exitCode, 1);
      expect(run.result?['failedBecause'], ['blocking_violation']);
      expect(filesOf(run.result), ['lib/added.dart judged changed']);
      expect(
        jsonList(run.result?['notes']).map((note) => unbroken(jsonText(note))),
        contains(
          contains(
            'from the list of changes at `$_list`, since the mark at '
            '`$_mark`, as the project was in no git repository when the '
            'mark was taken, although it is in one now',
          ),
        ),
      );
      expect(
        unbroken(jsonText(jsonList(run.result?['warnings']).single)),
        startsWith(
          'warning: the mark at `$_mark` was taken when the project was in '
          'no git repository',
        ),
      );
      expect(unbroken(run.err), contains('git does not check it'));
    });
  });

  group('gate, used wrongly with --changes,', () {
    test('fails with a usage error in a repository, and for a mark taken '
        'in one', () async {
      final repository = ThrowawayRepository.at(
        await temporaryProject({
          ...publishablePackage,
          '.gitignore': '.dart_tool/\n',
          'analysis_options.yaml': adoptsCore,
          'lib/clean.dart': 'int one() => 1;\n',
        }),
      )..commit();
      await _markIn(repository.root);
      _listIn(repository.root);

      final inRepository = await runGate(repository.root, _sinceTheMark);
      Directory(p.join(repository.root, '.git')).deleteSync(recursive: true);
      final markInRepository = await runGate(repository.root, _sinceTheMark);

      _expectUsageError(
        inRepository,
        'The project is in a git repository, and git says what changed',
      );
      _expectUsageError(
        markInRepository,
        'The mark at `$_mark` was taken in a git repository',
      );
    });

    test('fails with a usage error without --since, also with '
        '--base', () async {
      final root = await _markedProject();
      _listIn(root);

      final alone = await runGate(root, [
        '--scope',
        'changed',
        '--changes',
        _list,
      ]);
      final withBase = await runGate(root, [
        '--scope',
        'changed',
        '--base',
        'HEAD',
        '--changes',
        _list,
      ]);

      for (final run in [alone, withBase]) {
        _expectUsageError(run, 'and belongs with `--since`.');
      }
    });

    test('fails with a usage error that says why for a list that cannot '
        'be read, is malformed, or names a path outside the '
        'project', () async {
      final root = await _markedProject();

      Future<String> errorOf(String? list) async {
        if (list == null) {
          File(p.join(root, _list)).deleteSync();
        } else {
          _write(root, _list, list);
        }
        final run = await runGate(root, _sinceTheMark);
        expect(run.exitCode, 2);
        expect(run.out, isEmpty);
        return unbroken(run.err);
      }

      const atTheList = 'The list of changes at `$_list` cannot be used: ';
      const before = '{"unknown": true}';
      expect(
        await errorOf('{"changed": ['),
        contains('${atTheList}it is not JSON.'),
      );
      expect(
        await errorOf(null),
        contains('assay could not read the list of changes at `$_list`'),
      );
      expect(
        await errorOf('{"changed": [], "removed": []}'),
        contains('it has the key `removed`'),
      );
      expect(
        await errorOf('{"changed": [{"path": "lib/a.dart"}]}'),
        contains('an entry of `changed` is no object of a `path` and a'),
      );
      expect(
        await errorOf('{"changed": [{"path": "lib/a.dart", "before": 1}]}'),
        contains('the `before` of `lib/a.dart` is none of'),
      );
      for (final outside in ['../a.dart', '/a.dart', r'lib\\a.dart', '']) {
        expect(
          await errorOf(
            '{"changed": [{"path": "$outside", "before": $before}]}',
          ),
          contains('which is not a path inside the project'),
        );
      }
      expect(
        await errorOf('{"deleted": ["lib/../../a.dart"]}'),
        contains('which is not a path inside the project'),
      );
      expect(
        await errorOf(
          '{"changed": [{"path": "lib/a.dart", "before": $before}], '
          '"deleted": ["lib/./a.dart"]}',
        ),
        contains('it names `lib/a.dart` twice'),
      );
      expect(
        await errorOf(
          '{"changed": [{"path": "lib/a.dart", "before": '
          '{"file": "before/none.dart"}}]}',
        ),
        contains(
          'assay could not read `before/none.dart`, which the list of '
          'changes at `$_list` gives as what `lib/a.dart` was before',
        ),
      );
    });
  });
}

/// Writes the baseline of the project at [root] with an entry more, as an
/// edit of the file writes it: one of `lib/clean.dart`, which the change
/// does not touch, so that the gate does not judge it and keeps it.
void _addEntryByHand(String root) {
  final file = File(p.join(root, Baseline.fileName));
  final baseline = Baseline.parse(file.readAsStringSync());
  file.writeAsStringSync(
    Baseline(
      growth: baseline.growth,
      entries: [
        ...baseline.entries,
        BaselineEntry(
          fingerprint: Fingerprint(
            rule: 'avoid_non_null_assertion',
            file: 'lib/clean.dart',
            lineDigest: lineDigestOf('int one(int? value) => value!;'),
            ordinal: 0,
          ),
        ),
      ],
    ).toText(),
  );
}
