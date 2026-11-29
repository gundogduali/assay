/// The command `gate --scope changed`, the judgement of a change, with
/// assay's own engine for real and a standard analysis command that is
/// recorded: which of the changed files it judges and what it writes. The
/// change is that of a project in no repository, as a list of changes
/// since a mark names it.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/listed_change.dart';
import '../support/standard_analysis.dart';
import '../support/temporary_project.dart';

const _report = '.dart_tool/assay/reports/gate-changed.txt';

const _changed = ['--scope', 'changed', '--reporter', 'json'];

/// The change of each project of a test, by its root.
final _changes = <String, ListedChange>{};

/// A project in no repository, with a blocking violation of a rule of
/// assay in `lib/violating.dart` and in `lib/untouched.dart` and none in
/// `lib/clean.dart`, with [files] added or in place of those. Its change
/// starts now.
Future<String> _project([Map<String, String> files = const {}]) async {
  final root = await temporaryProject({
    ...publishablePackage,
    'analysis_options.yaml': adoptsCore,
    'lib/violating.dart': assertion,
    'lib/untouched.dart': assertion,
    'lib/clean.dart': 'int one() => 1;\n',
    ...files,
  });
  _changes[root] = await ListedChange.start(root);
  return root;
}

/// Records that the change of the project at [root] touched the file at
/// [file], a path relative to the root with forward slashes.
void _touch(String root, String file) => _changes[root]?.touch(file);

/// The options of `gate` that judge the change of the project at [root].
List<String> _since(String root) =>
    _changes[root]?.options ?? fail('The project has no change.');

void main() {
  group('gate --scope changed, in a project in no repository, takes the '
      'changed files from the list of changes:', () {
    test('a touched file with a blocking violation fails the gate, and the '
        'result names the scope, the changed file and the path of the full '
        'report', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      final run = await runGate(root, [..._changed, ..._since(root)]);

      expect(run.exitCode, 1);
      expect(run.err, isEmpty);
      expect(run.result, containsPair('command', 'gate'));
      expect(run.result, containsPair('scope', 'changed'));
      expect(run.result, containsPair('verdict', 'fail'));
      expect(run.result, containsPair('failedBecause', ['blocking_violation']));
      expect(run.result, containsPair('report', {'path': _report}));
      expect(filesOf(run.result), ['lib/violating.dart judged changed']);
      expect(violationsOf(run.result), [
        'blocking assay avoid_non_null_assertion lib/violating.dart:1:35',
      ]);
    });

    test('the same file passes once it is fixed, with nothing to hand '
        'over', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');
      File(
        p.join(root, 'lib', 'violating.dart'),
      ).writeAsStringSync(assertionFixed);

      final run = await runGate(root, [..._changed, ..._since(root)]);

      expect(run.exitCode, 0);
      expect(run.result, containsPair('verdict', 'pass'));
      expect(filesOf(run.result), ['lib/violating.dart judged changed']);
    });

    test('a file with a blocking violation that the change did not touch '
        'does not matter', () async {
      final root = await _project();
      _touch(root, 'lib/clean.dart');

      final run = await runGate(root, [..._changed, ..._since(root)]);

      expect(run.exitCode, 0);
      expect(filesOf(run.result), ['lib/clean.dart judged changed']);
      expect(violationsOf(run.result), isEmpty);
    });

    test('a touched file that does not compile fails the gate and is '
        'listed as not judged', () async {
      final root = await _project({
        'lib/broken.dart': '$doesNotCompile$assertion',
      });
      _touch(root, 'lib/broken.dart');

      final run = await runGate(root, [..._changed, ..._since(root)]);

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['compile_error']));
      expect(filesOf(run.result), ['lib/broken.dart not_judged changed']);
      expect(violationsOf(run.result), isEmpty);
    });
  });

  group('gate --scope changed runs the two engines on the changed files:', () {
    test('the standard analysis command is called once, with the changed '
        'files it judges and no other', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');
      _touch(root, 'lib/clean.dart');
      final analysis = RecordedRuns(stdout: reportOf(const []));

      await runGate(root, [
        ..._changed,
        ..._since(root),
      ], setup: RunSetup(analysis: analysis));

      expect(analysis.calls, hasLength(1));
      expect(analysis.calls.single.arguments, [
        'analyze',
        '--format=json',
        p.join(root, 'lib', 'clean.dart'),
        p.join(root, 'lib', 'violating.dart'),
      ]);
    });

    test('a blocking SDK lint in a changed file fails the gate, an advisory '
        'one is reported and does not, and what the command reports in a '
        'file that is not a changed file is left out', () async {
      final root = await _project();
      _touch(root, 'lib/clean.dart');
      final clean = p.join(root, 'lib', 'clean.dart');
      final elsewhere = diagnostic(
        code: 'unawaited_futures',
        file: p.join(root, 'lib', 'untouched.dart'),
        severity: 'WARNING',
      );
      final advisoryOnly = RecordedRuns(
        stdout: reportOf([
          diagnostic(code: 'prefer_single_quotes', file: clean),
          elsewhere,
        ]),
        exitCode: 2,
      );
      final withBlocking = RecordedRuns(
        stdout: reportOf([
          diagnostic(
            code: 'unawaited_futures',
            file: clean,
            severity: 'WARNING',
          ),
        ]),
        exitCode: 2,
      );

      final advisory = await runGate(root, [
        ..._changed,
        ..._since(root),
      ], setup: RunSetup(analysis: advisoryOnly));
      final blocking = await runGate(root, [
        ..._changed,
        ..._since(root),
      ], setup: RunSetup(analysis: withBlocking));

      expect(advisory.exitCode, 0);
      expect(violationsOf(advisory.result), [
        'advisory sdk prefer_single_quotes lib/clean.dart:1:1',
      ]);
      expect(blocking.exitCode, 1);
      expect(violationsOf(blocking.result), [
        'blocking sdk unawaited_futures lib/clean.dart:1:1',
      ]);
    });
  });

  group('gate --scope changed, where assay.gate.fail_on_advisory is '
      'true,', () {
    test('fails on an advisory SDK lint in a changed file, and not on one '
        'in a file that is not a changed file', () async {
      final root = await _project({
        'analysis_options.yaml':
            '${adoptsCore}assay:\n  gate:\n    fail_on_advisory: true\n',
      });
      _touch(root, 'lib/clean.dart');
      RecordedRuns advisoryIn(String file) => RecordedRuns(
        stdout: reportOf([
          diagnostic(
            code: 'prefer_single_quotes',
            file: p.join(root, 'lib', file),
          ),
        ]),
        exitCode: 1,
      );

      final changed = await runGate(root, [
        ..._changed,
        ..._since(root),
      ], setup: RunSetup(analysis: advisoryIn('clean.dart')));
      final elsewhere = await runGate(root, [
        ..._changed,
        ..._since(root),
      ], setup: RunSetup(analysis: advisoryIn('untouched.dart')));

      expect(changed.exitCode, 1);
      expect(changed.result, containsPair('verdict', 'fail'));
      expect(
        changed.result,
        containsPair('failedBecause', ['advisory_violation']),
      );
      expect(violationsOf(changed.result), [
        'advisory sdk prefer_single_quotes lib/clean.dart:1:1',
      ]);
      expect(elsewhere.exitCode, 0);
      expect(violationsOf(elsewhere.result), isEmpty);
    });
  });

  group('gate --scope changed, with no changed files,', () {
    test('passes, and runs no engine: neither '
        'engine is given an empty list, which would mean the whole '
        'project', () async {
      final root = await _project();
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final run = await runGate(root, [
        ..._changed,
        ..._since(root),
      ], setup: RunSetup(analysis: analysis));

      expect(run.exitCode, 0);
      expect(run.result, containsPair('verdict', 'pass'));
      expect(run.result, containsPair('scope', 'changed'));
      expect(filesOf(run.result), isEmpty);
      expect(violationsOf(run.result), isEmpty);
      expect(analysis.calls, isEmpty);
    });

    test('passes as well when every changed file is one the gate does not '
        'judge: a file that is not Dart, a file under .dart_tool/ and a '
        'file in an excluded path', () async {
      final root = await _project({
        'analysis_options.yaml':
            '${adoptsCore}analyzer:\n  exclude:\n    - lib/legacy/**\n',
        'README.md': '# A project\n',
        '.dart_tool/build/generated.dart': assertion,
        'lib/legacy/old.dart': assertion,
      });
      _touch(root, 'README.md');
      _touch(root, '.dart_tool/build/generated.dart');
      _touch(root, 'lib/legacy/old.dart');
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final run = await runGate(root, [
        ..._changed,
        ..._since(root),
      ], setup: RunSetup(analysis: analysis));

      expect(run.exitCode, 0);
      expect(filesOf(run.result), isEmpty);
      expect(analysis.calls, isEmpty);
    });

    test('passes as well when every changed file is generated code, by its '
        'name or by the header that declares it generated code, and counts '
        'both among the files that the configuration excludes', () async {
      const generated =
          '// GENERATED CODE - DO NOT MODIFY BY HAND\n\n'
          '// ignore_for_file: some_lint\n\n'
          '$assertion';
      final root = await _project({
        'lib/model.g.dart': assertion,
        'lib/model.mapper.dart': generated,
      });
      _touch(root, 'lib/model.g.dart');
      _touch(root, 'lib/model.mapper.dart');
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final run = await runGate(root, [
        ..._changed,
        ..._since(root),
      ], setup: RunSetup(analysis: analysis));

      expect(run.exitCode, 0);
      expect(filesOf(run.result), isEmpty);
      expect(violationsOf(run.result), isEmpty);
      expect(analysis.calls, isEmpty);
      expect(
        unbroken(unframed(fullReportOf(root, _report))),
        contains(
          '0 changed files, 0 judged: the Dart files that the configuration '
          'does not exclude. The other files of the change: 2 that the '
          'configuration excludes. ',
        ),
      );
    });
  });

  group('gate --scope changed, on a configuration error,', () {
    test('fails with the exit code 2 and the error as the message, and '
        'judges nothing', () async {
      final root = await _project({
        'analysis_options.yaml':
            '${adoptsCore}assay:\n  excluded:\n    - lib/legacy/**\n',
      });
      _touch(root, 'lib/violating.dart');
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final run = await runGate(root, [
        ..._changed,
        ..._since(root),
      ], setup: RunSetup(analysis: analysis));

      expect(run.exitCode, 2);
      expect(run.result, containsPair('verdict', 'fail'));
      expect(
        run.result,
        containsPair('failedBecause', ['configuration_error']),
      );
      expect(analysis.calls, isEmpty);
    });
  });

  group('gate --scope changed, with nothing that says what the change is,', () {
    test('exits with 2 and says what to do when there is nothing to tell '
        'the change by: no repository, and no mark', () async {
      final root = await _project();

      final run = await runGate(root, _changed);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(
        unbroken(run.err),
        startsWith(
          '`gate --scope changed` has no change to judge: the project is in '
          'no git repository, so git cannot say what changed. Judge the '
          'change since a mark or a commit with `--since` or `--base`, or '
          'run `assay gate` to judge the whole project. ',
        ),
      );
      expect(run.err, contains('Usage: assay gate [arguments]'));
    });
  });

  group('gate --scope changed writes for a person', () {
    test('the full report of the gate, and below it where the changed '
        'files came from and where the full report is', () async {
      final root = await _project({'README.md': '# A project\n'});
      _touch(root, 'lib/violating.dart');
      _touch(root, 'README.md');

      final run = await runGate(root, ['--scope', 'changed', ..._since(root)]);

      expect(run.exitCode, 1);
      expect(titlesIn(run.out), [
        'assay gate',
        'Violations',
        'Rules',
        'x FAIL',
      ]);
      expect(rowsOfBox(run.out, 'assay gate').last, 'Files   1 changed');
      expect(rowsOfBox(run.out, 'Violations').skip(2), [
        'lib/violating.dart  1 violation',
        'x  1:35  avoid_non_null_assertion  blocking',
      ]);
      expect(rowsOfBox(run.out, 'x FAIL'), [
        '1 blocking * 0 advisory * 1 of 1 file',
        '-> Next: fix the blocking violations, then run `assay gate --scope '
            'changed --since',
        '   $listedChangeMark --changes $listedChangeList` again.',
      ]);
      expect(run.out.split('\n\n').last, '''
Changed files: from the list of changes at `$listedChangeList`, since the mark at
`$listedChangeMark`, as the project is in no git repository. 1 changed file, 1 judged:
the Dart files that the configuration does not exclude. The other files of the change: 1 that is no
Dart file.
Full report: $_report
''');
    });

    test('the same in the full report, which closes with the timings', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      await runGate(root, [..._changed, ..._since(root)]);

      expect(
        unbroken(unframed(fullReportOf(root, _report))),
        matches(
          RegExp(
            '^Preset core Rules 11 Files 1 changed .* '
            'Changed files: from the list of changes at `.*`, since the mark '
            r'at `.*`, as the project is in no git repository\. 1 changed '
            'file, 1 '
            r'judged: the Dart files that the configuration does not exclude\. '
            r"Timings: assay's engine \d+\.\d s \* cross-file pass \d+\.\d s "
            r'\* project-file checks \d+\.\d s \* standard analysis command '
            r'\d+\.\d s \* merge \d+\.\d s \* total \d+\.\d s $',
          ),
        ),
      );
    });

    test('the same counts under the same names in the head of the '
        'full report, in what it says of the changed files and in the '
        'message, where the one changed Dart file does not compile: one '
        'changed file, none judged, one not judged', () async {
      final root = await _project({
        'lib/broken.dart': doesNotCompile,
        'README.md': '# A project\n',
      });
      _touch(root, 'lib/broken.dart');
      _touch(root, 'README.md');

      await runGate(root, [..._changed, ..._since(root)]);

      final full = fullReportOf(root, _report);
      final report = unbroken(unframed(full));
      expect(rowsOfBox(full, 'assay gate').last, 'Files   1 changed');
      expect(
        rowsOfBox(full, 'x FAIL').first,
        '0 blocking * 0 advisory * 0 of 0 files * 1 not judged',
      );
      expect(
        report,
        contains(
          'is in no git repository. 1 changed file, 0 judged, 1 not judged: '
          'the Dart files that the configuration does not exclude. The '
          'other files of the change: 1 that is no Dart file. ',
        ),
      );
    });

    test('that nothing changed, when no file did', () async {
      final root = await _project();

      final run = await runGate(root, ['--scope', 'changed', ..._since(root)]);

      expect(run.exitCode, 0);
      expect(titlesIn(run.out), ['assay gate', 'ok PASS']);
      expect(rowsOfBox(run.out, 'assay gate').last, 'Files   0 changed');
      expect(rowsOfBox(run.out, 'ok PASS'), [
        '0 blocking * 0 advisory * 0 of 0 files',
      ]);
      expect(run.out.split('\n\n').last, '''
Changed files: from the list of changes at `$listedChangeList`, since the mark at
`$listedChangeMark`, as the project is in no git repository. None changed.
Full report: $_report
''');
    });
  });

  group('gate --scope changed edits no source file and applies no fix:', () {
    test('after a run, every file of the project outside .dart_tool/assay/ '
        'is as it was, and what it wrote is the full report and, before it, '
        'the list of changes', () async {
      final root = await _project({'lib/broken.dart': doesNotCompile});
      _touch(root, 'lib/violating.dart');
      _touch(root, 'lib/broken.dart');
      bool isOwn(String path) => path.startsWith('.dart_tool/assay/');
      final before = filesBelow(root, isLeftOut: isOwn);
      final ownBefore = filesBelow(root).keys.where(isOwn).toSet();

      final run = await runGate(root, [..._changed, ..._since(root)]);

      expect(run.exitCode, 1);
      expect(filesBelow(root, isLeftOut: isOwn), before);
      expect(filesBelow(root).keys.where(isOwn).toSet().difference(ownBefore), {
        _report,
        listedChangeList,
      });
    });
  });
}
