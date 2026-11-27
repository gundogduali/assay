/// The command `gate --scope changed` where the change changed the
/// configuration, with assay's own engine for real and a standard analysis
/// command that is recorded: the changes are listed in the result and the
/// full report, and fail nothing. Before the change is the configuration
/// mark of the mark the change is judged since in a project in no
/// repository, and the options files at the commit of the mark in a
/// repository. The same with
/// the real standard analysis command is in
/// `gate_command_fixture_test.dart`.
library;

import 'dart:io';

import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/listed_change.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _options = 'analysis_options.yaml';

const List<String> _changedAsJson = [
  '--scope',
  'changed',
  '--reporter',
  'json',
];

const _report = '.dart_tool/assay/reports/gate-changed.txt';

/// The root options file of a project that adopts the core preset and
/// switches the rule `avoid_dynamic` off.
const _dynamicOff = '${adoptsCore}assay:\n  rules:\n    avoid_dynamic: false\n';

/// The start of a root options file that adopts the core preset and
/// includes one file more, whose name follows.
const _includesCoreAnd = 'include:\n  - package:assay_lints/core.yaml\n  -';

/// The change that [_dynamicOff] is against [adoptsCore], as the JSON
/// reporter writes it.
const Map<String, Object> _switchedOff = {
  'key': 'assay.rules.avoid_dynamic.enabled',
  'before': true,
  'after': false,
};

/// A project that adopts the core preset, with [files] added or in place
/// of its files, and its root directory.
Future<String> _project([Map<String, String> files = const {}]) =>
    temporaryProject({
      ...publishablePackage,
      _options: adoptsCore,
      'lib/clean.dart': 'int one() => 1;\n',
      ...files,
    });

/// The same project as a throwaway repository in which everything is
/// committed but what the Dart tools keep.
Future<ThrowawayRepository> _repository([
  Map<String, String> files = const {},
]) async => ThrowawayRepository.at(await _project(files))
  ..write('.gitignore', '.dart_tool/\n')
  ..commit();

/// Writes [content] to the file of the project at [root] at [file] and
/// records the touch in the change of the project.
void _writesInChange(String root, String file, String content) {
  writeFile(root, file, content);
  touched(root, file);
}

/// Runs `gate --scope changed` for the change of the project at [root].
Future<GateRunOutcome> _gate(String root) =>
    runGate(root, [..._changedAsJson, ...changeOptions(root)]);

/// Runs `gate --scope changed` for the change of the project at [root],
/// with the console reporter.
Future<GateRunOutcome> _console(String root) =>
    runGate(root, ['--scope', 'changed', ...changeOptions(root)]);

/// Bytes that are no text in UTF-8.
const List<int> _notText = [0xff, 0xfe, 0x00, 0x80, 0xc3, 0x28];

/// What a run says among its notes where the root options file could not
/// be read before the change.
const _beforeNotRead =
    'Configuration: the root options file could not be read before the '
    'change, so it is not known what the change did to the configuration, '
    'and no configuration change is listed.';

/// Expects of the gate in the project at [root], whose root options file
/// could not be read before the change and can be now, that it passes,
/// lists no configuration change and says why: on standard output below
/// the console report, and at the end of the full report.
Future<void> _expectNothingListedAndSaidSo(String root) async {
  final run = await _gate(root);
  final console = await _console(root);

  expect(run.exitCode, 0);
  expect(run.result?['configurationChanges'], isEmpty);
  expect(unbroken(console.out), contains(_beforeNotRead));
  expect(unbroken(fullReportOf(root, _report)), contains(_beforeNotRead));
}

void main() {
  group('gate --scope changed, in a project in no repository,', () {
    test('lists a rule that was switched off after the mark was first '
        'taken, in its result, its message and the full report, and '
        'still passes', () async {
      final root = await _project();
      await startChange(root);
      _writesInChange(root, _options, _dynamicOff);

      final run = await _gate(root);

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(run.result?['verdict'], 'pass');
      expect(run.result?['failedBecause'], isEmpty);
      expect(run.result?['configurationChanges'], [_switchedOff]);
      expect(rowsOfBox(fullReportOf(root, _report), 'Configuration changes'), [
        'Key                                Before  After',
        '------------------------------------------------',
        'assay.rules.avoid_dynamic.enabled  true    false',
      ]);
    });

    test('lists a move from the strict preset down to the recommended one '
        'as the preset, the three strict language modes that are off now, '
        'the six limits that are looser and the limit of '
        'max_cognitive_complexity, which is gone, and none of the SDK lints '
        'that only the strict preset switches on', () async {
      final root = await _project({
        _options: 'include: package:assay_lints/strict.yaml\n',
      });
      await startChange(root);
      _writesInChange(
        root,
        _options,
        'include: package:assay_lints/recommended.yaml\n',
      );

      final run = await _gate(root);

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(run.result?['verdict'], 'pass');
      expect(run.result?['configurationChanges'], [
        {'key': 'preset', 'before': 'strict', 'after': 'recommended'},
        for (final mode in strictLanguageModes)
          {'key': 'analyzer.language.$mode', 'before': true, 'after': false},
        for (final (rule, before, after) in const [
          ('max_function_length', 40, 60),
          ('max_cyclomatic_complexity', 10, 15),
          ('max_cognitive_complexity', 15, null),
          ('max_nesting_depth', 3, 4),
          ('max_parameters', 4, 6),
          ('max_file_length', 400, 600),
          ('max_widget_nesting', 7, 10),
        ])
          {'key': 'assay.rules.$rule.max', 'before': before, 'after': after},
      ]);
    });

    test('lists what one line takes away of the strict preset for the '
        'analyzer: the six severities under an `analyzer.errors` that is '
        'a word, and every SDK lint under a `linter.rules` that is '
        'one', () async {
      const strict = 'include: package:assay_lints/strict.yaml\n';
      final root = await _project({_options: strict});
      await startChange(root);
      _writesInChange(root, _options, '${strict}analyzer:\n  errors: none\n');

      final severitiesLost = await _gate(root);
      _writesInChange(root, _options, '${strict}linter:\n  rules: none\n');
      final lintsLost = await _gate(root);

      expect(severitiesLost.result?['configurationChanges'], [
        for (final code in const [
          'avoid_dynamic_calls',
          'cancel_subscriptions',
          'discarded_futures',
          'empty_catches',
          'unawaited_futures',
          'use_build_context_synchronously',
        ])
          {'key': 'analyzer.errors.$code', 'before': 'warning', 'after': null},
      ]);
      final lints = jsonList(lintsLost.result?['configurationChanges']);
      expect(lints, hasLength(199));
      expect(
        lints,
        contains(
          equals({
            'key': 'linter.rules.unawaited_futures',
            'before': true,
            'after': false,
          }),
        ),
      );
    });

    test('writes a limit that is gone with the preset as not set, where '
        'the change moved from the recommended preset down to core', () async {
      final root = await _project({
        _options: 'include: package:assay_lints/recommended.yaml\n',
      });
      await startChange(root);
      _writesInChange(root, _options, adoptsCore);

      final run = await _gate(root);

      expect(run.exitCode, 0);
      expect(run.result?['configurationChanges'], hasLength(18));
      expect(
        run.result?['configurationChanges'],
        contains(
          equals({
            'key': 'assay.rules.max_parameters.max',
            'before': 6,
            'after': null,
          }),
        ),
      );
    });

    test(
      'sees a change that a shell command made to the options file, '
      'which the list does not name: the file is read as it is now',
      () async {
        final root = await _project();
        await startChange(root);
        writeFile(
          root,
          _options,
          '${adoptsCore}assay:\n  exclude: ["lib/legacy/**"]\n',
        );

        final run = await _gate(root);

        expect(run.exitCode, 0);
        expect(run.result?['configurationChanges'], [
          {
            'key': 'assay.exclude',
            'before': [
              '**/*.g.dart',
              '**/*.freezed.dart',
              '**/*.gen.dart',
              '**/*.mocks.dart',
              '**/app_localizations.dart',
              '**/app_localizations_*.dart',
            ],
            'after': ['lib/legacy/**'],
          },
        ]);
      },
    );

    test('lists a change in an options file that the root options file '
        'includes, against that file as it was', () async {
      const shared = 'assay:\n  rules:\n    avoid_dynamic: {enabled: true}\n';
      final root = await _project({
        _options: '$_includesCoreAnd shared.yaml\n',
        'shared.yaml': shared,
      });
      await startChange(root);
      writeFile(root, 'shared.yaml', shared.replaceFirst('true', 'false'));

      final run = await _gate(root);

      expect(run.exitCode, 0);
      expect(run.result?['configurationChanges'], [_switchedOff]);
    });

    test('lists nothing where the configuration is as it was, and its '
        'message does not mention the configuration', () async {
      final root = await _project({_options: _dynamicOff});
      await startChange(root);
      _writesInChange(root, 'lib/clean.dart', 'int two() => 2;\n');

      final run = await _gate(root);

      expect(run.exitCode, 0);
      expect(run.result?['configurationChanges'], isEmpty);
    });

    test('lists nothing for a change that was made and undone again', () async {
      final root = await _project();
      await startChange(root);
      _writesInChange(root, _options, _dynamicOff);
      final changed = await _gate(root);
      _writesInChange(root, _options, '# As before.\n$adoptsCore');

      final undone = await _gate(root);

      expect(changed.result?['configurationChanges'], [_switchedOff]);
      expect(undone.exitCode, 0);
      expect(undone.result?['configurationChanges'], isEmpty);
    });

    test('fails on a configuration that has become invalid, as a '
        'configuration error, and lists the changes once it is valid '
        'again', () async {
      final root = await _project();
      await startChange(root);
      _writesInChange(root, _options, '$_dynamicOff    avoid_dynamik: false\n');

      final invalid = await _gate(root);
      _writesInChange(root, _options, _dynamicOff);
      final valid = await _gate(root);

      expect(invalid.exitCode, 2);
      expect(invalid.result?['verdict'], 'fail');
      expect(invalid.result?['failedBecause'], ['configuration_error']);
      expect(invalid.result?['configurationChanges'], isEmpty);
      expect(valid.exitCode, 0);
      expect(valid.result?['configurationChanges'], [_switchedOff]);
    });

    test('does not know what the change did to the configuration where '
        'the root options file could not be read when the mark was '
        'first taken, not text in UTF-8 or a directory of that name: no '
        'configuration change is listed, and the run says so', () async {
      final notText = await _project();
      File(p.join(notText, _options)).writeAsBytesSync(_notText);
      final directory = await _project();
      File(p.join(directory, _options)).deleteSync();
      Directory(p.join(directory, _options)).createSync();

      for (final root in [notText, directory]) {
        await startChange(root);
        if (root == directory) Directory(p.join(root, _options)).deleteSync();
        _writesInChange(root, _options, _dynamicOff);

        await _expectNothingListedAndSaidSo(root);
      }
    });

    test('says nothing of the kind where the root options file was read '
        'before the change, or was not there', () async {
      final read = await _project();
      final none = await _project();
      File(p.join(none, _options)).deleteSync();

      for (final root in [read, none]) {
        await startChange(root);
        _writesInChange(root, _options, _dynamicOff);
        final console = await _console(root);

        expect(console.exitCode, 0);
        expect(unbroken(console.out), isNot(contains('could not be read')));
      }
      expect((await _gate(read)).result?['configurationChanges'], [
        _switchedOff,
      ]);
      expect(
        (await _gate(none)).result?['configurationChanges'],
        contains(containsPair('key', 'preset')),
      );
    });
  });

  group('gate --scope changed, in a throwaway repository,', () {
    test(
      'lists a rule that was switched off since the commit of the mark, before '
      'a commit of the change and after it, and still passes',
      () async {
        final repository = await _repository();
        await startChange(repository.root);
        repository.write(_options, _dynamicOff);

        final uncommitted = await _gate(repository.root);
        repository.commit('A commit of the change');
        final committed = await _gate(repository.root);

        for (final run in [uncommitted, committed]) {
          expect(run.err, isEmpty);
          expect(run.exitCode, 0);
          expect(run.result?['verdict'], 'pass');
          expect(run.result?['configurationChanges'], [_switchedOff]);
        }
      },
    );

    test('compares with the options file at the commit that is checked '
        'out where no mark is given: a change that was never committed is '
        'one, like every other difference from that commit', () async {
      final repository = await _repository();
      repository.write(_options, _dynamicOff);

      final run = await runGate(repository.root, _changedAsJson);

      expect(run.exitCode, 0);
      expect(run.result?['configurationChanges'], [_switchedOff]);
    });

    test('does not know what the change did to the configuration where '
        'the root options file at the commit of the mark is not text in UTF-8: '
        'no configuration change is listed, and the run says so', () async {
      final root = await _project();
      File(p.join(root, _options)).writeAsBytesSync(_notText);
      final repository = ThrowawayRepository.at(root)
        ..write('.gitignore', '.dart_tool/\n')
        ..commit();
      await startChange(repository.root);
      repository.write(_options, _dynamicOff);

      await _expectNothingListedAndSaidSo(repository.root);
    });

    test('reads an options file of the project that the root options file '
        'includes as it was at the commit of the mark', () async {
      const shared = 'assay:\n  rules:\n    avoid_dynamic: false\n';
      final repository = await _repository({
        _options: '$_includesCoreAnd shared.yaml\n',
        'shared.yaml': shared,
      });
      await startChange(repository.root);
      repository
        ..write('shared.yaml', shared.replaceFirst('false', 'true'))
        ..commit('A commit of the change');

      final run = await _gate(repository.root);

      expect(run.exitCode, 0);
      expect(run.result?['configurationChanges'], [
        {
          'key': 'assay.rules.avoid_dynamic.enabled',
          'before': false,
          'after': true,
        },
      ]);
    });

    test(
      'takes an included options file of the project that was not there '
      'at the commit of the mark for none, also when it is there now',
      () async {
        final repository = await _repository({
          _options: '$_includesCoreAnd later.yaml\n',
        });
        await startChange(repository.root);
        repository.write(
          'later.yaml',
          'assay:\n  rules:\n    avoid_dynamic: false\n',
        );

        final run = await _gate(repository.root);

        expect(run.exitCode, 0);
        expect(run.result?['configurationChanges'], [_switchedOff]);
      },
    );

    test('lists nothing where the options files are as they were at the '
        'commit of the mark', () async {
      final repository = await _repository({_options: _dynamicOff});
      await startChange(repository.root);
      repository.write('lib/clean.dart', 'int two() => 2;\n');

      final run = await _gate(repository.root);

      expect(run.exitCode, 0);
      expect(run.result?['configurationChanges'], isEmpty);
    });
  });

  group('gate --scope changed, in a throwaway repository whose options '
      'file switches an SDK lint on and raises it to a warning, which '
      'makes it blocking,', () {
    /// The root options file, with the lint switched on or off as
    /// [switched] says and at the severity [severity].
    String options({String switched = 'true', String severity = 'warning'}) =>
        '''
${adoptsCore}analyzer:
  errors:
    unawaited_futures: $severity
linter:
  rules:
    unawaited_futures: $switched
''';

    /// A file that the lint reports, which the change adds with the
    /// change of the options file that keeps the lint from reporting it.
    const unawaited = 'Future<void> go() async {\n  Future<void>.value();\n}\n';

    test('lists the lint that the change switched off under '
        '`linter.rules`, in its result, its message and the full report, '
        'and still passes: nothing reports what the lint would', () async {
      final repository = await _repository({_options: options()});
      await startChange(repository.root);
      repository
        ..write(_options, options(switched: 'false'))
        ..write('lib/unawaited.dart', unawaited);

      final run = await _gate(repository.root);

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(run.result?['verdict'], 'pass');
      expect(run.result?['failedBecause'], isEmpty);
      expect(run.result?['configurationChanges'], [
        {
          'key': 'linter.rules.unawaited_futures',
          'before': true,
          'after': false,
        },
      ]);
      expect(
        rowsOfBox(
          fullReportOf(repository.root, _report),
          'Configuration changes',
        ).last,
        'linter.rules.unawaited_futures  true    false',
      );
    });

    test('lists the severity that the change set to `ignore` or lowered to '
        '`info` under `analyzer.errors`, and the entry it removed', () async {
      final changes = <String, Object?>{};
      for (final MapEntry(key: severity, value: after) in {
        'ignore': options(severity: 'ignore'),
        'info': options(severity: 'info'),
        null: options().replaceFirst(
          'analyzer:\n  errors:\n    unawaited_futures: warning\n',
          '',
        ),
      }.entries) {
        final repository = await _repository({_options: options()});
        await startChange(repository.root);
        repository.write(_options, after);

        final run = await _gate(repository.root);

        expect(run.exitCode, 0);
        changes['$severity'] = run.result?['configurationChanges'];
      }

      expect(changes, {
        for (final severity in ['ignore', 'info', null])
          '$severity': [
            {
              'key': 'analyzer.errors.unawaited_futures',
              'before': 'warning',
              'after': severity,
            },
          ],
      });
    });
  });

  group('gate --scope changed, in a project below the root of its '
      'repository,', () {
    test('lists what the change changed in an options file above the '
        'project that the options file of the project includes: git holds '
        'what that file was at the commit of the mark', () async {
      final workspace = await temporaryProject({
        ...publishablePackage,
        '.gitignore': '.dart_tool/\n',
        _options: adoptsCore,
        'app/$_options': 'include: ../$_options\n',
        'app/lib/clean.dart': 'int one() => 1;\n',
      });
      final root = p.join(workspace, 'app');
      // The project has the packages of the directory above it.
      writeFile(
        root,
        '.dart_tool/package_config.json',
        fullReportOf(
          workspace,
          '.dart_tool/package_config.json',
        ).replaceAll('"rootUri":"../"', '"rootUri":"../../"'),
      );
      final repository = ThrowawayRepository.at(workspace)..commit();
      await startChange(root);
      final before = await _gate(root);
      repository.write(_options, _dynamicOff);

      final run = await _gate(root);

      expect(before.result?['configurationChanges'], isEmpty);
      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(run.result?['configurationChanges'], [_switchedOff]);
    });
  });
}
