/// The command `gate --scope changed` and the new suppressions of a change:
/// which suppressions of the changed files it lists as new against the
/// before-state that a list of changes or git gives, and what a new
/// suppression does to the verdict. assay's own engine judges for real and
/// the standard analysis command is recorded. Each repository is a
/// throwaway one in a temporary directory outside the project.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/gate_runs.dart';
import '../support/listed_change.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const List<String> _changed = ['--scope', 'changed', '--reporter', 'json'];

/// The arguments of `gate` that judge the change of the project at [root]
/// since its mark, with the JSON reporter.
List<String> _ofChange(String root) => [..._changed, ...changeOptions(root)];

const _suppression = '// ignore: assay/avoid_non_null_assertion\n';

const _justification = '// The caller has checked it.\n';

const _first = 'int firstOf(List<int>? items) => items!.first;\n';

/// A Dart file with a justified suppression of a blocking violation, on its
/// line 2, and below it a blocking violation that nothing suppresses, on
/// its line 4.
const _suppressedOnce = '$_justification$_suppression$assertion$_first';

/// The files of a project with [_suppressedOnce] in `lib/suppressed.dart`,
/// with [files] added or in place of it.
Map<String, String> _files(Map<String, String> files) => {
  ...publishablePackage,
  'analysis_options.yaml': adoptsCore,
  'lib/suppressed.dart': _suppressedOnce,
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

/// The change puts [after] where [before] stands in the file of the project
/// at [root] at [file]: an edit, which carries both texts.
void _editsInChange(
  String root,
  String file, {
  required String before,
  required String after,
}) {
  final path = File(_absolute(root, file));
  path.writeAsStringSync(path.readAsStringSync().replaceFirst(before, after));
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

/// The suppressions of [result], a result as the JSON reporter writes it,
/// each as `<file>:<line> <codes> <justified or not>` and, for a new
/// suppression, ` new`.
List<String> _suppressionsOf(Map<String, Object?>? result) => [
  for (final suppression
      in result?['suppressions'] as List<Object?>? ?? const [])
    if (suppression case {
      'file': final String file,
      'line': final int line,
      'codes': final List<Object?> codes,
      'justified': final bool justified,
      'new': final bool isNew,
    })
      '$file:$line ${codes.join(', ')} '
          '${justified ? 'justified' : 'no justification'}'
          '${isNew ? ' new' : ''}',
];

/// How many new suppressions [result] counts.
Object? _countOf(Map<String, Object?>? result) =>
    (result?['summary'] as Map<String, Object?>?)?['newSuppressions'];

void main() {
  group('gate --scope changed, with the before-state of a list of '
      'changes,', () {
    test('lists a justified suppression that the change added as new, '
        'apart from the violations, and passes', () async {
      final root = await _project();
      _editsInChange(
        root,
        'lib/suppressed.dart',
        before: _first,
        after: '$_justification$_suppression$_first',
      );

      final run = await runGate(root, _ofChange(root));

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(run.result, containsPair('verdict', 'pass'));
      expect(violationsOf(run.result), isEmpty);
      expect(_suppressionsOf(run.result), [
        'lib/suppressed.dart:2 assay/avoid_non_null_assertion justified',
        'lib/suppressed.dart:5 assay/avoid_non_null_assertion justified new',
      ]);
      expect(_countOf(run.result), 1);
    });

    test('lists a suppression that names the rule by its name alone as new, '
        'and it hides the violation as the prefixed form does', () async {
      final root = await _project();
      _editsInChange(
        root,
        'lib/suppressed.dart',
        before: _first,
        after: '$_justification// ignore: avoid_non_null_assertion\n$_first',
      );

      final run = await runGate(root, _ofChange(root));

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(violationsOf(run.result), isEmpty);
      expect(_suppressionsOf(run.result), [
        'lib/suppressed.dart:2 assay/avoid_non_null_assertion justified',
        'lib/suppressed.dart:5 avoid_non_null_assertion justified new',
      ]);
      expect(_countOf(run.result), 1);
    });

    test('fails on a suppression without a justification that the change '
        'added, through the rule, and lists it as new as well', () async {
      final root = await _project();
      _editsInChange(
        root,
        'lib/suppressed.dart',
        before: _first,
        after: '$_suppression$_first',
      );

      final run = await runGate(root, _ofChange(root));

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['blocking_violation']));
      expect(violationsOf(run.result), [
        'blocking assay suppression_requires_justification '
            'lib/suppressed.dart:4:1',
      ]);
      expect(_suppressionsOf(run.result), [
        'lib/suppressed.dart:2 assay/avoid_non_null_assertion justified',
        'lib/suppressed.dart:4 assay/avoid_non_null_assertion '
            'no justification new',
      ]);
      expect(_countOf(run.result), 1);
    });

    test('counts every suppression of a file as new where the before-state '
        'is not known: a full overwrite of a file that existed', () async {
      final root = await _project();
      // The same content again: what the file held before is not carried.
      _writesInChange(root, 'lib/suppressed.dart', _suppressedOnce);

      final run = await runGate(root, _ofChange(root));

      expect(run.exitCode, 1);
      expect(_suppressionsOf(run.result), [
        'lib/suppressed.dart:2 assay/avoid_non_null_assertion justified new',
      ]);
      expect(_countOf(run.result), 1);
    });

    test('counts every suppression of a file the change created as '
        'new', () async {
      final root = await _project();
      _writesInChange(
        root,
        'lib/created.dart',
        '// The file mirrors a channel.\n'
            '// ignore_for_file: assay/avoid_non_null_assertion\n'
            '$assertion'
            '$_suppression$_first',
      );

      final run = await runGate(root, _ofChange(root));

      expect(_suppressionsOf(run.result), [
        'lib/created.dart:2 assay/avoid_non_null_assertion justified new',
        'lib/created.dart:4 assay/avoid_non_null_assertion '
            'no justification new',
      ]);
      expect(_countOf(run.result), 2);
    });

    test('lists a new suppression that names the rule on justifications '
        'like any other, and it silences nothing: the gate fails through '
        'the rule', () async {
      final root = await _project();
      _editsInChange(
        root,
        'lib/suppressed.dart',
        before: _first,
        after:
            '// ignore: assay/suppression_requires_justification, '
            'assay/avoid_non_null_assertion\n'
            '$_first',
      );

      final run = await runGate(root, _ofChange(root));

      expect(run.exitCode, 1);
      expect(violationsOf(run.result), [
        'blocking assay suppression_requires_justification '
            'lib/suppressed.dart:4:1',
      ]);
      expect(_suppressionsOf(run.result), [
        'lib/suppressed.dart:2 assay/avoid_non_null_assertion justified',
        'lib/suppressed.dart:4 assay/suppression_requires_justification, '
            'assay/avoid_non_null_assertion no justification new',
      ]);
      expect(_countOf(run.result), 1);
    });

    test('lists the new suppression of a changed file that does not '
        'compile too, which is not judged: the result counts it and the '
        'message names it', () async {
      final root = await _project();
      _editsInChange(
        root,
        'lib/suppressed.dart',
        before: _first,
        after: '$_justification$_suppression$_first$doesNotCompile',
      );

      final run = await runGate(root, _ofChange(root));

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['compile_error']));
      expect(filesOf(run.result), ['lib/suppressed.dart not_judged changed']);
      // The suppressions of a result are those of its judged files.
      expect(_suppressionsOf(run.result), isEmpty);
      expect(_countOf(run.result), 1);
    });
  });

  group('gate --scope changed, with the before-state of git: the file at '
      'the commit of the mark,', () {
    test('lists a suppression that the change added as new, and not one '
        'the commit of the mark holds, also where it moved', () async {
      final repository = await _repository();
      // The mark is taken here, with what is checked out.
      await startChange(repository.root);
      repository.write(
        'lib/suppressed.dart',
        'int zero = 0;\n'
            '\n'
            '$_justification$_suppression$assertion'
            '$_justification$_suppression$_first',
      );

      final run = await runGate(repository.root, _ofChange(repository.root));

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(_suppressionsOf(run.result), [
        'lib/suppressed.dart:4 assay/avoid_non_null_assertion justified',
        'lib/suppressed.dart:7 assay/avoid_non_null_assertion justified new',
      ]);
      expect(_countOf(run.result), 1);
    });

    test('keeps a suppression new that the change committed: the '
        'before-state is the commit of the mark', () async {
      final repository = await _repository();
      await startChange(repository.root);
      repository
        ..write(
          'lib/suppressed.dart',
          _suppressedOnce.replaceFirst(
            _first,
            '$_justification$_suppression$_first',
          ),
        )
        ..commit('The change is committed');

      final run = await runGate(repository.root, _ofChange(repository.root));

      expect(_suppressionsOf(run.result), [
        'lib/suppressed.dart:2 assay/avoid_non_null_assertion justified',
        'lib/suppressed.dart:5 assay/avoid_non_null_assertion justified new',
      ]);
    });

    test('counts every suppression as new in a file git does not track '
        'yet, and in a file the change renamed: at its new path it has no '
        'before-state', () async {
      final repository = await _repository({
        'lib/old_name.dart': '$_justification$_suppression$assertion',
      });
      await startChange(repository.root);
      repository
        ..write('lib/added.dart', '$_justification$_suppression$assertion')
        ..git(['mv', 'lib/old_name.dart', 'lib/new_name.dart']);

      final run = await runGate(repository.root, _ofChange(repository.root));

      expect(run.exitCode, 0);
      expect(_suppressionsOf(run.result), [
        'lib/added.dart:2 assay/avoid_non_null_assertion justified new',
        'lib/new_name.dart:2 assay/avoid_non_null_assertion justified new',
      ]);
      expect(_countOf(run.result), 2);
    });

    test('asks git for the before-state only of a changed file that holds '
        'a suppression, and of the options file, which it compares the '
        'configuration with, where the change is the one since the commit '
        'that is checked out', () async {
      final repository = await _repository({
        'lib/plain.dart': 'int one() => 1;\n',
      });
      repository
        ..write('lib/plain.dart', 'int two() => 2;\n')
        ..write('lib/suppressed.dart', '$_suppressedOnce\nint zero = 0;\n');
      final log = p.join(temporaryDirectory(), 'git.log');

      final run = await runGate(
        repository.root,
        _changed,
        setup: RunSetup(git: loggedGit(log)),
      );

      expect(filesOf(run.result), [
        'lib/plain.dart judged changed',
        'lib/suppressed.dart judged changed',
      ]);
      final asked = [
        for (final call in File(log).readAsLinesSync())
          if (call.contains('ls-tree')) call,
      ];
      expect(asked, [
        endsWith('-- lib/suppressed.dart'),
        endsWith('-- analysis_options.yaml'),
      ]);
    }, testOn: '!windows');
  });
}
