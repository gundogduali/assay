/// The end-to-end smoke test of the first milestone: one fixture project that
/// adopts the core preset, judged by both hosts as a project's developer
/// reaches them. The analyzer host is the real standard analysis command,
/// `dart analyze`, with assay's plugin loaded by the analysis server. The
/// command-line host is the real program, `assay check`, started outside the
/// project's packages as the globally activated command is.
///
/// The test prints the time each host needs on the fixture. Each rule walks
/// the syntax tree itself, so the analyzer host pays one traversal per rule
/// per file, and these times are where that cost is watched as rules are
/// added.
///
/// It is slow: the analysis server compiles assay's plugin on first use, and
/// the test makes it do so.
@Tags(['slow', 'end_to_end'])
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/hosts.dart';

const _fixture = 'end_to_end_project';

/// The one violation of each of five blocking rules that the fixture
/// has, as `<rule> <file>:<line>:<column>`, in the order of the files. The
/// places are read off the fixture's source by hand.
const _violations = [
  'avoid_dynamic lib/dynamic_value.dart:1:17',
  'avoid_non_null_assertion lib/non_null_assertion.dart:2:14',
  'no_placeholder_implementation lib/placeholder.dart:1:31',
  'avoid_swallowed_errors lib/swallowed_error.dart:4:5',
  'suppression_requires_justification lib/unjustified_suppression.dart:2:3',
];

void main() {
  group('a fixture project that adopts the core preset and has one violation '
      'of each of five blocking rules, a justified suppression and a '
      'clean file,', () {
    late AnalysisRun analyzed;
    late AnalysisRun analyzedAgain;
    late CheckRun checked;

    setUpAll(() async {
      await resolveFixture(_fixture);

      // The analysis server keeps the plugins it compiled in its state
      // directory, under `.plugin_manager`. In an empty state directory it
      // has to compile assay's plugin, so the first run below always pays
      // the first compile, whatever ran on this machine before.
      final state = await Directory.systemTemp.createTemp('assay_state_');
      addTearDown(() => state.delete(recursive: true));
      final inNewState = {'ANALYZER_STATE_LOCATION_OVERRIDE': state.path};

      final first = Stopwatch()..start();
      analyzed = await runAnalysisCommand(_fixture, environment: inNewState);
      first.stop();
      final compiled = Directory(
        p.join(state.path, '.plugin_manager'),
      ).existsSync();

      final second = Stopwatch()..start();
      analyzedAgain = await runAnalysisCommand(
        _fixture,
        environment: inNewState,
      );
      second.stop();

      final program = Stopwatch()..start();
      checked = await runCheckProgram(_fixture);
      program.stop();

      final files = checked.result['files'];
      // The test run shows these lines; the times are what they are for.
      // ignore: avoid_print
      print(
        [
          'end-to-end times on Dart ${Platform.version.split(' ').first}, '
              'fixture $_fixture: '
              '${files is List ? files.length : '?'} files, '
              '${_violations.length} rules.',
          '  analyzer host, dart analyze, first run'
              '${compiled ? ', the analysis server compiles the plugin' : ''}'
              ': ${_seconds(first)}',
          if (!compiled)
            '    The analysis server did not use the new state directory, '
                'so the plugin may have been compiled before this run.',
          '  analyzer host, dart analyze, second run, the plugin is '
              'compiled: ${_seconds(second)}',
          "  assay's engine, assay check started from source: "
              '${_seconds(program)}',
        ].join('\n'),
      );
    });

    test('shows the five violations in the real standard analysis command, '
        'with the plugin loaded, under their rule names at warning '
        'severity, shows nothing for the justified suppression or the '
        'clean file, and the command exits non-zero', () {
      expect(analyzed.diagnostics, [
        for (final violation in _violations) 'WARNING $violation',
      ]);
      expect(analyzed.exitCode, isNot(0));
    });

    test('gets the same from the standard analysis command once the plugin '
        'is compiled', () {
      expect(analyzedAgain.diagnostics, analyzed.diagnostics);
      expect(analyzedAgain.exitCode, analyzed.exitCode);
    });

    test('shows the same five violations in the real '
        '`assay check --reporter json`, with the verdict fail and the exit '
        'code 1', () {
      expect(checked.violations, _violations);
      expect(checked.result['verdict'], 'fail');
      expect(checked.result['failedBecause'], ['blocking_violation']);
      expect(checked.result['config'], containsPair('preset', 'core'));
      expect(checked.exitCode, 1);
    });

    test('gets the same set of violations from both hosts, by rule, file, '
        'line and column', () {
      expect(checked.violations.toSet(), {
        for (final diagnostic in analyzed.diagnostics)
          diagnostic.substring(diagnostic.indexOf(' ') + 1),
      });
    });
  });
}

String _seconds(Stopwatch watch) =>
    '${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} s';
