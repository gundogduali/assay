/// The command `gate --scope changed` where the source of the changed
/// files spells the path of a file otherwise than the file system does, and
/// where a changed Dart file is not among the files assay's engine judges:
/// with assay's own engine for real and a standard analysis command that is
/// recorded. No changed file disappears, whatever its path is spelled like.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/configuration_marks.dart';
import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _session = 'abc123';

const _report = '.dart_tool/assay/reports/gate-changed-s-abc123.txt';

const List<String> _ofSession = [
  '--scope',
  'changed',
  '--reporter',
  'json',
  '--session',
  _session,
];

/// A project in a throwaway repository that ignores `.dart_tool/`, all of
/// it committed, with [files] besides its options file, and with the
/// session first observed at that commit.
Future<ThrowawayRepository> _repository(Map<String, String> files) async {
  final root = await temporaryProject({
    ...publishablePackage,
    'analysis_options.yaml': adoptsCore,
    '.gitignore': '.dart_tool/\n',
    ...files,
  });
  final repository = ThrowawayRepository.at(root)..commit();
  observeSession(
    projectRoot: root,
    session: _session,
    by: SessionObserver.sessionStart,
    means: ObservationMeans(
      configurationMark: markOf(root),
      now: () => theDayOfTheGate,
      git: hermeticGit,
    ),
  );
  return repository;
}

/// Whether the file system of the temporary directories takes [one] and
/// [other] for the name of one file.
///
/// It is asked while the tests are declared, so the directory it tries in
/// is its own to delete.
bool _areOneName(String one, String other) {
  final directory = Directory.systemTemp.createTempSync('assay_names_');
  try {
    File(p.join(directory.path, one)).createSync();
    return File(p.join(directory.path, other)).existsSync();
  } finally {
    directory.deleteSync(recursive: true);
  }
}

/// The compile errors of [result], a result as the JSON reporter writes
/// it, each as `<file> <code>`.
List<String> _compileErrorsOf(Map<String, Object?>? result) => [
  for (final error in result?['compileErrors'] as List<Object?>? ?? const [])
    if (error case {'file': final String file, 'code': final String code})
      '$file $code',
];

void main() {
  group('gate --scope changed judges a changed file whose path git spells '
      'otherwise than the file system:', () {
    test('`lib/assay_probe.dart`, renamed on disk to `lib/Assay_Probe.dart` '
        'in a repository that ignores case, is judged, and fails the gate '
        'by its blocking violation', () async {
      final repository = await _repository({
        'lib/assay_probe.dart': assertionFixed,
      });
      repository.git(['config', 'core.ignorecase', 'true']);
      File(
        p.join(repository.root, 'lib', 'assay_probe.dart'),
      ).renameSync(p.join(repository.root, 'lib', 'Assay_Probe.dart'));
      repository.write('lib/Assay_Probe.dart', assertion);
      // Git names the file as its index does.
      expect(
        repository.git(['diff-index', '--name-only', 'HEAD', '--']),
        'lib/assay_probe.dart',
      );

      final run = await runGate(repository.root, _ofSession);

      expect(run.exitCode, 1);
      expect(filesOf(run.result), ['lib/Assay_Probe.dart judged changed']);
      expect(violationsOf(run.result), [
        'blocking assay avoid_non_null_assertion lib/Assay_Probe.dart:1:35',
      ]);
      expect(
        unbroken(fullReportOf(repository.root, _report)),
        contains('1 changed file, 1 judged: '),
      );
    }, skip: _areOneName('Probe', 'probe') ? null : _noSuchFileSystem);

    test('a new file whose name the file system holds decomposed, `u` and '
        'U+0308, while git names it composed, is judged, and fails the gate '
        'by its blocking violation', () async {
      final repository = await _repository({
        'lib/clean.dart': 'int one() => 1;\n',
      });
      repository
        ..git(['config', 'core.precomposeunicode', 'true'])
        ..write('lib/über.dart', assertion);
      expect(
        repository.git(['ls-files', '-z', '--others', '--exclude-standard']),
        'lib/über.dart\x00',
      );

      final run = await runGate(repository.root, _ofSession);

      expect(run.exitCode, 1);
      expect(filesOf(run.result), ['lib/über.dart judged changed']);
      expect(violationsOf(run.result), [
        'blocking assay avoid_non_null_assertion lib/über.dart:1:35',
      ]);
    }, skip: _areOneName('ü', 'ü') ? null : _noSuchFileSystem);

    test('the before-state of such a file is asked by the path git names '
        'it by: a suppression it held at the session base is not a new '
        'suppression', () async {
      const suppressed =
          '// The text is checked by the caller.\n'
          '// ignore: assay/avoid_non_null_assertion\n'
          'int lengthOf(String? text) => text!.length;\n';
      final repository = await _repository({
        'lib/assay_probe.dart': suppressed,
      });
      repository.git(['config', 'core.ignorecase', 'true']);
      File(
        p.join(repository.root, 'lib', 'assay_probe.dart'),
      ).renameSync(p.join(repository.root, 'lib', 'Assay_Probe.dart'));
      repository.write(
        'lib/Assay_Probe.dart',
        '$suppressed\nint one() => 1;\n',
      );

      final run = await runGate(repository.root, _ofSession);

      expect(run.exitCode, 0);
      expect(filesOf(run.result), ['lib/Assay_Probe.dart judged changed']);
      expect(
        run.result,
        containsPair('summary', containsPair('newSuppressions', 0)),
      );
    }, skip: _areOneName('Probe', 'probe') ? null : _noSuchFileSystem);
  });

  group('gate --scope changed, for a changed Dart file that exists, that '
      'the configuration does not exclude and that is not among the files '
      "assay's engine judges,", () {
    test('fails as not judged, with the reason that assay could not judge '
        'the file: a file in a directory that cannot be listed', () async {
      final repository = await _repository({
        'lib/clean.dart': 'int one() => 1;\n',
        'lib/locked/hidden.dart': assertionFixed,
      });
      repository.write('lib/locked/hidden.dart', assertion);
      final locked = p.join(repository.root, 'lib', 'locked');
      // The directory can be entered and cannot be listed.
      Process.runSync('chmod', ['300', locked]);
      addTearDown(() => Process.runSync('chmod', ['700', locked]));
      if (_canBeListed(locked)) {
        markTestSkipped('The directory can be listed all the same.');
        return;
      }

      final run = await runGate(repository.root, _ofSession);

      expect(run.exitCode, 1);
      expect(run.result, containsPair('verdict', 'fail'));
      expect(run.result, containsPair('failedBecause', ['compile_error']));
      expect(filesOf(run.result), [
        'lib/locked/hidden.dart not_judged changed',
      ]);
      expect(_compileErrorsOf(run.result), [
        'lib/locked/hidden.dart file_could_not_be_judged',
      ]);
      expect(
        messageOf(run.result).text,
        allOf(
          startsWith(
            'assay gate: FAIL - scope: changed files - 0 blocking, '
            '0 advisory, 1 file not judged, 1 changed file\n',
          ),
          contains('assay could not judge this file'),
        ),
      );
      expect(
        unbroken(fullReportOf(repository.root, _report)),
        contains(
          '1 changed file, 0 judged, 1 not judged: the Dart files that '
          'the configuration does not exclude. ',
        ),
      );
    }, testOn: '!windows');
  });

  group('gate --scope changed accounts for every changed file in what it '
      'says of them:', () {
    test('the changed files it keeps, judged or not, and of the other '
        'files of the change those the configuration excludes, those that '
        'are no Dart files, those in a directory that holds no source of '
        'the project and those the change deleted', () async {
      final repository = await _repository({
        'analysis_options.yaml':
            '${adoptsCore}analyzer:\n  exclude:\n    - lib/generated/**\n',
        'lib/changing.dart': assertionFixed,
        'lib/leaving.dart': 'int two() => 2;\n',
        'lib/generated/made.dart': 'int three() => 3;\n',
        'README.md': '# A project\n',
      });
      repository
        ..write('lib/changing.dart', 'int four() => 4;\n')
        ..write('lib/generated/made.dart', assertion)
        ..write('README.md', '# The project\n')
        ..write('notes.txt', 'A note.\n')
        ..write('.scratch/try.dart', assertion)
        ..delete('lib/leaving.dart');

      final run = await runGate(repository.root, [
        '--scope',
        'changed',
        '--session',
        _session,
      ]);

      expect(run.exitCode, 0);
      expect(
        unbroken(run.out),
        contains(
          '1 changed file, 1 judged: the Dart files that the '
          'configuration does not exclude. The other files of the change: '
          '1 that the configuration excludes, 2 that are no Dart files, 1 '
          'in a directory that holds no source of the project, 1 that the '
          'change deleted. ',
        ),
      );
    });
  });
}

const _noSuchFileSystem =
    'The file system does not take the two spellings for one name.';

bool _canBeListed(String directory) {
  try {
    Directory(directory).listSync();
    return true;
  } on FileSystemException {
    return false;
  }
}
