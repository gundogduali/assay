/// A project whose own dependencies need a version of the analyzer package
/// outside the range of assay's plugin. It adopts assay through
/// `assay_lints` alone, which depends on nothing, so nothing of assay takes
/// part in the resolution of the project; the analysis server resolves the
/// plugin apart from it.
///
/// The fixture is judged as a developer of such a project reaches both
/// hosts: by the real standard analysis command with the plugin loaded,
/// and by the real command-line program, activated into a throwaway pub
/// cache and called as the bare command `assay`.
///
/// It is slow, and it needs the network where the pub cache of the machine
/// does not hold the packages of the fixture yet.
@Tags(['slow', 'end_to_end'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../support/activated_program.dart';
import '../support/fixtures.dart';
import '../support/hosts.dart';
import '../support/json_values.dart';

const _fixture = 'other_analyzer_project';

/// The one violation of the fixture, as `<rule> <file>:<line>:<column>`,
/// read off its source by hand.
const _violation = 'avoid_non_null_assertion lib/non_null_assertion.dart:8:35';

void main() {
  group('a fixture project that depends on another version of the analyzer '
      'package than the plugin of assay accepts, and has assay_lints, by '
      'path, as its one development dependency,', () {
    late AnalysisRun analyzed;
    late ActivatedRun checked;

    setUpAll(() async {
      await _resolve(fixtureProject(_fixture));
      final program = await activateProgram();
      analyzed = await runAnalysisCommand(_fixture);
      checked = await program.run([
        'check',
        '--reporter',
        'json',
      ], workingDirectory: fixtureProject(_fixture));
    });

    test('resolves its dependencies, to a version of the analyzer package '
        'outside the range of the plugin', () {
      final plugin = _majorRangeOfThePlugin();
      final resolved = _resolvedMajorOf('analyzer');

      expect(
        resolved < plugin.from || resolved >= plugin.below,
        isTrue,
        reason:
            'The fixture resolves analyzer $resolved, and the plugin takes '
            '${plugin.from} up to ${plugin.below}.',
      );
    });

    test('depends on no package of assay but assay_lints', () {
      final pubspec = loadYaml(
        File(
          p.join(fixtureProject(_fixture), 'pubspec.yaml'),
        ).readAsStringSync(),
      );

      expect(
        pubspec,
        containsPair('dev_dependencies', {
          'assay_lints': {'path': '../../../../assay_lints'},
        }),
      );
      expect(pubspec, containsPair('dependencies', isNot(contains('assay'))));
      expect(
        pubspec,
        containsPair('dependencies', isNot(contains('assay_cli'))),
      );
      expect(pubspec, isNot(contains('dependency_overrides')));
    });

    test('gets the violation of the rule of assay from the real standard '
        'analysis command, with the plugin loaded', () {
      expect(analyzed.diagnostics, ['WARNING $_violation']);
      expect(analyzed.exitCode, isNot(0));
    });

    test('gets the same violation from the real `assay check`', () {
      expect(checked.exitCode, 1, reason: checked.err);
      final result = jsonDecode(checked.out) as Map<String, Object?>;

      expect(result['config'], containsPair('preset', 'core'));
      expect(result['failedBecause'], ['blocking_violation']);
      expect(
        [
          for (final violation in jsonList(result['violations']))
            if (violation case {
              'rule': final String rule,
              'file': final String file,
              'range': {
                'startLine': final int line,
                'startColumn': final int column,
              },
            })
              '$rule $file:$line:$column',
        ],
        [_violation],
      );
    });
  });
}

/// Resolves the packages of the project at [root]: from the pub cache of
/// the machine where it holds them, and else from the package repository.
/// The fixture takes packages that the workspace itself does not resolve.
Future<void> _resolve(String root) async {
  for (final arguments in [
    ['pub', 'get', '--offline'],
    ['pub', 'get'],
  ]) {
    final process = await Process.start(
      Platform.resolvedExecutable,
      arguments,
      workingDirectory: root,
    );
    final output = [
      process.stdout.transform(utf8.decoder).join(),
      process.stderr.transform(utf8.decoder).join(),
    ];
    final exitCode = await process.exitCode.timeout(
      const Duration(minutes: 3),
      onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
    if (exitCode == 0) return;
    if (arguments.last != '--offline') {
      fail(
        'The project at $root did not resolve (exit code $exitCode):\n'
        '${(await Future.wait(output)).join('\n')}',
      );
    }
  }
}

/// The major version of the package named [name] that the fixture
/// resolves, read from the pubspec of the package its package
/// configuration names.
int _resolvedMajorOf(String name) {
  final root = fixtureProject(_fixture);
  final configuration =
      jsonDecode(
            File(
              p.join(root, '.dart_tool', 'package_config.json'),
            ).readAsStringSync(),
          )
          as Map<String, Object?>;
  for (final package in jsonList(configuration['packages'])) {
    if (package case {
      'name': final String found,
      'rootUri': final String uri,
    } when found == name) {
      final directory = p.fromUri(
        Uri.directory(p.join(root, '.dart_tool')).resolve(uri),
      );
      final pubspec = loadYaml(
        File(p.join(directory, 'pubspec.yaml')).readAsStringSync(),
      );
      return int.parse(
        ((pubspec as YamlMap)['version'] as String).split('.').first,
      );
    }
  }
  fail('The fixture resolves no package named $name.');
}

/// The major versions of the analyzer package that the plugin of assay
/// accepts: from `from` up to, and without, `below`.
({int from, int below}) _majorRangeOfThePlugin() {
  final pubspec = loadYaml(
    File(
      p.join(workspaceRoot(), 'packages', 'assay', 'pubspec.yaml'),
    ).readAsStringSync(),
  );
  final constraint =
      ((pubspec as YamlMap)['dependencies'] as YamlMap)['analyzer'] as String;
  final range = RegExp(
    r'^>=(\d+)\.\d+\.\d+ <(\d+)\.0\.0$',
  ).firstMatch(constraint);
  if (range == null) {
    fail('The plugin takes the analyzer package as `$constraint`.');
  }
  final [from, below] = [
    for (final bound in range.groups([1, 2])) int.parse(bound ?? ''),
  ];
  return (from: from, below: below);
}
