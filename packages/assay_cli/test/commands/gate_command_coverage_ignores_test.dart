/// The command `gate` and the new coverage-ignore comments of a change:
/// which comments of the changed files it lists as new against the
/// before-state that a list of changes or git gives, that they change no
/// verdict, and that the project judgement lists none. assay's own engine
/// judges for real and the standard analysis command is recorded. Each
/// repository is a throwaway one in a temporary directory outside the
/// project.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/json_schema.dart';
import '../support/listed_change.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const List<String> _changed = ['--scope', 'changed', '--reporter', 'json'];

/// The arguments of `gate` that judge the change of the project at [root]
/// since its mark, with the JSON reporter.
List<String> _ofChange(String root) => [..._changed, ...changeOptions(root)];

/// A function that only logs, on its line 1, which a comment takes out of
/// the coverage count.
const _logs = "void log() => print('log'); // coverage:ignore-line\n";

/// A region of two lines, from its line 1 to its line 3.
const _region =
    '// coverage:ignore-start\n'
    "void debug() => print('debug');\n"
    '// coverage:ignore-end\n';

const _plain = 'int one() => 1;\n';

/// The files of a project with [_logs] in `lib/logs.dart`, with [files]
/// added or in place of it.
Map<String, String> _files(Map<String, String> files) => {
  ...publishablePackage,
  'analysis_options.yaml': adoptsCore,
  'lib/logs.dart': _logs,
  ...files,
};

/// A project in no repository with [_files], whose change starts now.
Future<String> _project([Map<String, String> files = const {}]) async {
  final root = await temporaryProject(_files(files));
  await startChange(root);
  return root;
}

/// The same project in a throwaway repository, all of it committed.
Future<ThrowawayRepository> _repository([
  Map<String, String> files = const {},
]) async =>
    ThrowawayRepository.at(await temporaryProject(_files(files)))..commit();

String _absolute(String root, String file) =>
    p.joinAll([root, ...p.posix.split(file)]);

/// The change writes [content] to the file of the project at [root] at
/// [file] as a whole, and the list of changes carries what it held before.
void _editsInChange(String root, String file, String content) {
  File(_absolute(root, file)).writeAsStringSync(content);
  touched(root, file);
}

/// The change writes [content] to the file of the project at [root] at
/// [file] as a whole: over what it held, which the list then does not
/// know, or as a new file.
void _writesInChange(String root, String file, String content) {
  final existedBefore = File(_absolute(root, file)).existsSync();
  writeFile(root, file, content);
  touched(root, file, beforeUnknown: existedBefore);
}

/// The new coverage-ignore comments of [result], a result as the JSON
/// reporter writes it, each as `<file>:<line>:<column> <kind>`.
List<String> _newIn(Map<String, Object?>? result) => [
  for (final added
      in result?['newCoverageIgnores'] as List<Object?>? ?? const [])
    if (added case {
      'file': final String file,
      'line': final int line,
      'column': final int column,
      'kind': final String kind,
      'identity': String(),
    })
      '$file:$line:$column $kind',
];

/// How many new coverage-ignore comments [result] counts.
Object? _countOf(Map<String, Object?>? result) =>
    (result?['summary'] as Map<String, Object?>?)?['newCoverageIgnores'];

void main() {
  group('gate --scope changed, with the before-state of a list of '
      'changes,', () {
    test('lists the coverage-ignore comments the change added as new, '
        'apart from the violations, and passes', () async {
      final root = await _project();
      _editsInChange(root, 'lib/logs.dart', '$_logs\n$_region');

      final run = await runGate(root, _ofChange(root));

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(run.result, containsPair('verdict', 'pass'));
      expect(_newIn(run.result), [
        'lib/logs.dart:3:1 start',
        'lib/logs.dart:5:1 end',
      ]);
      expect(_countOf(run.result), 2);
      expect(mismatches(run.result, readResultSchema()), isEmpty);
    });

    test('does not list a comment that only moved, and lists one whose '
        'line the change edited', () async {
      final root = await _project({'lib/logs.dart': '$_logs$_region'});
      _editsInChange(
        root,
        'lib/logs.dart',
        '$_plain\n$_region'
            "void log() => print('changed'); // coverage:ignore-line\n",
      );

      final run = await runGate(root, _ofChange(root));

      expect(_newIn(run.result), ['lib/logs.dart:6:33 line']);
      expect(_countOf(run.result), 1);
    });

    test('counts every comment of a file as new where the before-state is '
        'not known, and of a file the change created, under lib/ or '
        'not', () async {
      final root = await _project();
      // The same content again: what the file held before is not carried.
      _writesInChange(root, 'lib/logs.dart', _logs);
      _writesInChange(root, 'test/logs_test.dart', _region);

      final run = await runGate(root, _ofChange(root));

      expect(run.exitCode, 0);
      expect(_newIn(run.result), [
        'lib/logs.dart:1:29 line',
        'test/logs_test.dart:1:1 start',
        'test/logs_test.dart:3:1 end',
      ]);
      expect(_countOf(run.result), 3);
    });

    test('changes no verdict: a change that fails for a blocking violation '
        'fails for it alone, and lists the comments as well', () async {
      final root = await _project();
      _editsInChange(root, 'lib/logs.dart', '$_logs$assertion');
      _writesInChange(root, 'lib/created.dart', '// coverage:ignore-file\n');

      final run = await runGate(root, _ofChange(root));

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['blocking_violation']));
      expect(_newIn(run.result), ['lib/created.dart:1:1 file']);
    });

    test('lists the new comment of a changed file that does not compile '
        'too, which fails the gate as a compile error only', () async {
      final root = await _project();
      _editsInChange(
        root,
        'lib/logs.dart',
        '$_logs$doesNotCompile// coverage:ignore-file\n',
      );

      final run = await runGate(root, _ofChange(root));

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['compile_error']));
      expect(_newIn(run.result), ['lib/logs.dart:5:1 file']);
    });

    test('lists them in the report for a person and in the full '
        'report', () async {
      final root = await _project();
      _editsInChange(root, 'lib/logs.dart', '$_logs$_region');
      const rows = [
        'Line  Comment',
        '---------------------------',
        'lib/logs.dart',
        '   2  coverage:ignore-start',
        '   4  coverage:ignore-end',
      ];

      final run = await runGate(root, [
        '--scope',
        'changed',
        ...changeOptions(root),
      ]);

      expect(run.exitCode, 0);
      expect(rowsOfBox(run.out, 'New coverage-ignore comments'), rows);
      expect(
        rowsOfBox(
          fullReportOf(root, '.dart_tool/assay/reports/gate-changed.txt'),
          'New coverage-ignore comments',
        ),
        rows,
      );
    });
  });

  group('gate --scope changed, with the before-state of git: the file at '
      'the commit of the mark,', () {
    test('lists a comment that the change added as new, and not one the '
        'commit of the mark holds, also where it moved', () async {
      final repository = await _repository();
      await startChange(repository.root);
      repository.write('lib/logs.dart', '$_plain\n$_region$_logs');

      final run = await runGate(repository.root, _ofChange(repository.root));

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(_newIn(run.result), [
        'lib/logs.dart:3:1 start',
        'lib/logs.dart:5:1 end',
      ]);
    });

    test('lists both ends of a region the change wrote a line into, and a '
        'comment for the whole file of a file it added a line to, so that '
        'no new line is hidden unlisted', () async {
      final repository = await _repository({
        'lib/region.dart': _region,
        'lib/generated.dart': '// coverage:ignore-file\n$_plain',
      });
      await startChange(repository.root);
      repository
        ..write(
          'lib/region.dart',
          _region.replaceFirst(
            '// coverage:ignore-end',
            "void more() => print('more');\n// coverage:ignore-end",
          ),
        )
        ..write(
          'lib/generated.dart',
          '// coverage:ignore-file\n${_plain}int two() => 2;\n',
        );

      final run = await runGate(repository.root, _ofChange(repository.root));

      expect(run.exitCode, 0);
      expect(_newIn(run.result), [
        'lib/generated.dart:1:1 file',
        'lib/region.dart:1:1 start',
        'lib/region.dart:4:1 end',
      ]);
    });

    test('counts every comment as new in a file git does not track yet, '
        'and none in a file the change only renamed: its before-state is '
        'that of the file it was renamed from', () async {
      final repository = await _repository({'lib/old_name.dart': _region});
      await startChange(repository.root);
      repository
        ..write('lib/added.dart', _logs)
        ..git(['mv', 'lib/old_name.dart', 'lib/new_name.dart']);

      final run = await runGate(repository.root, _ofChange(repository.root));

      expect(run.exitCode, 0);
      expect(_newIn(run.result), ['lib/added.dart:1:29 line']);
      expect(_countOf(run.result), 1);
    });

    test('asks git for the before-state of no changed file that holds no '
        'such comment and no suppression: only of the options file, which '
        'it compares the configuration with', () async {
      final repository = await _repository({'lib/plain.dart': _plain});
      repository
        ..write('lib/plain.dart', 'int two() => 2;\n')
        ..write('lib/logs.dart', "void log() => print('log');\n");
      final log = p.join(temporaryDirectory(), 'git.log');

      final run = await runGate(
        repository.root,
        _changed,
        setup: RunSetup(git: loggedGit(log)),
      );

      expect(filesOf(run.result), [
        'lib/logs.dart judged changed',
        'lib/plain.dart judged changed',
      ]);
      expect(_newIn(run.result), isEmpty);
      final asked = [
        for (final call in File(log).readAsLinesSync())
          if (call.contains('ls-tree')) call,
      ];
      expect(asked, [endsWith('-- analysis_options.yaml')]);
    }, testOn: '!windows');
  });

  test('gate --scope changed reads the before-states of the changed files '
      'that hold a suppression or a coverage-ignore comment at once, and '
      'once for both: one run of git that names their objects and one that '
      'writes them', () async {
    const suppressed =
        '// The text is set by then.\n'
        '// ignore: avoid_non_null_assertion\n'
        'int lengthOf(String? text) => text!.length;\n';
    final repository = await _repository({
      for (var index = 1; index <= 3; index++)
        'lib/f$index.dart': '$suppressed$_region',
    });
    for (var index = 1; index <= 3; index++) {
      repository.write('lib/f$index.dart', '$suppressed$_region$_plain');
    }
    final log = p.join(temporaryDirectory(), 'git.log');

    final run = await runGate(
      repository.root,
      _changed,
      setup: RunSetup(git: loggedGit(log)),
    );

    expect(run.exitCode, 0, reason: run.err);
    final asked = [
      for (final call in File(log).readAsLinesSync())
        // The options file is read on its own, by `cat-file`.
        if ((call.contains('ls-tree') && call.contains('lib/f')) ||
            call.startsWith('show '))
          call,
    ];
    expect(asked, [
      allOf(
        contains('ls-tree -z --long'),
        endsWith('-- lib/f1.dart lib/f2.dart lib/f3.dart'),
      ),
      startsWith('show --no-textconv '),
    ]);
  }, testOn: '!windows');

  test('the project judgement of the gate lists no coverage-ignore comment, '
      'as it judges no change', () async {
    final root = await temporaryProject(_files({'lib/region.dart': _region}));

    final run = await runGate(root, ['--reporter', 'json']);

    expect(run.exitCode, 0);
    expect(run.result, containsPair('scope', 'project'));
    expect(run.result, containsPair('newCoverageIgnores', isEmpty));
    expect(_countOf(run.result), 0);
    expect(mismatches(run.result, readResultSchema()), isEmpty);
  });
}
