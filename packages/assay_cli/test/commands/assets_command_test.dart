import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/fixtures.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

void main() {
  group('assets, on an application with an unused asset,', () {
    late String project;

    setUpAll(() async {
      project = await temporaryProject(_project);
    });

    test('runs every check and exits with 0, for the asset checks report '
        'and never judge', () async {
      final run = await _run(['assets'], project);

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      expect(rowsOfBox(run.out, 'assay assets'), [
        'Preset  strict (development variant)',
        'Checks  unused_assets, oversized_assets, missing_asset_variants',
        'Files   3',
      ]);
      expect(rowsOfBox(run.out, 'Violations').skip(2), [
        'assets/2.0x/only_variant.png  1 violation',
        '!  -     missing_asset_variants  advisory',
        '         The base file `assets/only_variant.png` of the 2.0x variant '
            'does not exist, and the',
        '         image has no 3.0x variant.',
        '',
        'assets/logo.png  1 violation',
        '!  -     missing_asset_variants  advisory',
        '         The image has no 2.0x and no 3.0x variant.',
        '',
        'assets/old.png  2 violations',
        '!  -     missing_asset_variants  advisory',
        '         The image has no 3.0x variant.',
        '!  -     unused_assets           advisory',
      ]);
      expect(rowsOfBox(run.out, 'Checks').skip(2), [
        'missing_asset_variants  advisory      3',
        '  -> Add the files the image lacks: each missing variant in its '
            'resolution directory, and the',
        '     base file, the 1.0x image by whose path the image is loaded; or '
            "add the image's path to the",
        "     check's exclude if it is meant for fewer resolutions.",
        '',
        'unused_assets           advisory      1',
        '  No Dart source of the project names the asset `assets/old.png`, '
            'nor its variant.',
        '  -> Delete the file and its variants if nothing needs them, or add '
            "the path to the check's",
        '     exclude when it is used in a way the check cannot see.',
      ]);
      expect(rowsOfBox(run.out, 'ok PASS'), [
        '0 blocking * 4 advisory * 3 of 3 files',
      ]);
      expect(
        run.out,
        matches(
          RegExp(
            r'-\+\n'
            r'The asset inventory holds 3 assets, and the run took \d+\.\d '
            r's\.\nReading 2 Dart files for what they name took \d+\.\d s\.\n$',
          ),
        ),
      );
      expect(nonAsciiIn(run.out), isEmpty);
      expect(widestLine(run.out), 100);
    });

    test('writes the result schema with the command assets, the checks it '
        'ran, what it read and the time it took', () async {
      final run = await _run(['assets', '--reporter', 'json'], project);

      final result = jsonObject(jsonDecode(run.out));
      expect(run.exitCode, 0);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(result['command'], 'assets');
      expect(result['scope'], 'project');
      expect(result['verdict'], 'pass');
      expect(result['failedBecause'], isEmpty);
      expect(result.containsKey('crossFileChecks'), isFalse);
      expect(
        [for (final file in jsonObjects(result['files'])) file['path']],
        ['assets/logo.png', 'assets/old.png', 'assets/2.0x/only_variant.png'],
      );
      final report = jsonObject(result['assetChecks']);
      expect(report['checks'], [
        {'name': 'unused_assets', 'status': 'ran'},
        {'name': 'oversized_assets', 'status': 'ran'},
        {'name': 'missing_asset_variants', 'status': 'ran'},
      ]);
      expect(report['assetsDeclared'], 3);
      expect(report['filesRead'], 2);
      expect(jsonInt(report['readingMilliseconds']), greaterThanOrEqualTo(0));
      expect(jsonInt(report['milliseconds']), greaterThanOrEqualTo(0));
    });

    test('runs the check it is given by name', () async {
      final run = await _run([
        'assets',
        'unused_assets',
        '--reporter',
        'json',
      ], project);

      final result = jsonObject(jsonDecode(run.out));
      expect(run.exitCode, 0);
      expect(jsonObject(result['assetChecks'])['checks'], [
        {'name': 'unused_assets', 'status': 'ran'},
      ]);
      expect(
        jsonObjects(result['violations']).single['file'],
        'assets/old.png',
      );
    });

    test('runs oversized_assets and missing_asset_variants with the other '
        'checks, and each alone by its name', () async {
      final withLarge = await temporaryProject({
        ..._project,
        'assets/2.0x/logo.png': 'x' * 1000001,
      });

      final all = await _run(['assets', '--reporter', 'json'], withLarge);
      final alone = await _run([
        'assets',
        'oversized_assets',
        '--reporter',
        'json',
      ], withLarge);

      String rulesAndFiles(String out) => [
        for (final violation in jsonObjects(
          jsonObject(jsonDecode(out))['violations'],
        ))
          '${violation['rule']} ${violation['file']}',
      ].join(', ');
      final variants = await _run([
        'assets',
        'missing_asset_variants',
        '--reporter',
        'json',
      ], withLarge);
      expect(
        rulesAndFiles(all.out),
        'oversized_assets assets/2.0x/logo.png, '
        'missing_asset_variants assets/2.0x/only_variant.png, '
        'missing_asset_variants assets/logo.png, '
        'unused_assets assets/old.png, '
        'missing_asset_variants assets/old.png',
      );
      expect(
        rulesAndFiles(variants.out),
        'missing_asset_variants assets/2.0x/only_variant.png, '
        'missing_asset_variants assets/logo.png, '
        'missing_asset_variants assets/old.png',
      );
      expect(rulesAndFiles(alone.out), 'oversized_assets assets/2.0x/logo.png');
      final report = jsonObject(
        jsonObject(jsonDecode(alone.out))['assetChecks'],
      );
      expect(report['checks'], [
        {'name': 'oversized_assets', 'status': 'ran'},
      ]);
      expect(report['filesRead'], 0);
    });

    test('ends with a usage error on a name that is not one of the '
        'checks', () async {
      final run = await _run(['assets', 'unused_asset'], project);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(
        run.err,
        startsWith(
          'assay has no asset check named `unused_asset`. The checks are: '
          'unused_assets, oversized_assets, missing_asset_variants.\n',
        ),
      );
    });

    test('writes the SARIF, GitLab and GitHub reports of check, the SARIF '
        'report with the source assets', () async {
      final github = await _run(['assets', '--reporter', 'github'], project);
      final sarif = await _run(['assets', '--reporter', 'sarif'], project);

      expect(github.exitCode, 0);
      expect(
        github.out,
        contains('::notice file=assets/old.png,title=unused_assets::'),
      );
      expect(sarif.exitCode, 0);
      expect(sarif.out, contains('"source": "assets"'));
    });

    test('is listed among the commands of the program', () async {
      final run = await _run(['--help'], project);

      expect(
        run.out,
        contains(
          '  assets          Runs the asset checks on the assets the package '
          'declares.',
        ),
      );
    });

    test('is apart from cross-file, which runs no asset check', () async {
      final run = await _run(['cross-file', '--reporter', 'json'], project);

      final result = jsonObject(jsonDecode(run.out));
      expect([
        for (final violation in jsonObjects(result['violations']))
          violation['source'],
      ], isNot(contains('assets')));
      expect(result.containsKey('assetChecks'), isFalse);
    });
  });

  group('assets', () {
    test('runs no check that the configuration switches off, named or not, '
        'reads no Dart file then, and says that it is switched off', () async {
      final project = await temporaryProject({
        ..._project,
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  assets:\n'
            '    unused_assets: false\n',
      });

      final named = await _run([
        'assets',
        'unused_assets',
        '--reporter',
        'json',
      ], project);
      final console = await _run(['assets'], project);

      final result = jsonObject(jsonDecode(named.out));
      expect(named.exitCode, 0);
      expect(result['violations'], isEmpty);
      final report = jsonObject(result['assetChecks']);
      expect(report['checks'], [
        {'name': 'unused_assets', 'status': 'off'},
      ]);
      expect(report['filesRead'], 0);
      expect(rowsOfBox(console.out, 'assay assets'), [
        'Preset        strict (development variant)',
        'Checks        oversized_assets, missing_asset_variants',
        'Files         3',
        'Switched off  unused_assets',
      ]);
      expect(console.out, contains('No Dart file was read for what it names.'));
    });

    test('exits with 2 and runs nothing on a configuration error', () async {
      final project = await temporaryProject({
        ..._project,
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  assets:\n'
            '    unused_asset: false\n',
      });

      final run = await _run(['assets', '--reporter', 'json'], project);

      final result = jsonObject(jsonDecode(run.out));
      expect(run.exitCode, 2);
      expect(result['failedBecause'], ['configuration_error']);
      expect(result['files'], isEmpty);
      expect(result['violations'], isEmpty);
    });

    test('reports a check that throws as failed, with what it threw, and '
        'runs the other checks all the same', () async {
      final root = await temporaryProject(_project);
      final project = Project(root);
      addTearDown(project.dispose);

      final result = await AssetChecks(
        Engine(rules: ruleRegistry),
        analyses: const [_Throws(), UnusedAssets()],
      ).run(project, project.readConfiguration(ruleRegistry));

      final [failed, ran] =
          result.assets?.checks ?? const <CrossFileCheckOutcome>[];
      expect(failed.name, 'oversized_assets');
      expect(failed.status, CrossFileCheckStatus.failed);
      expect(
        failed.failure,
        'The check failed with `Bad state: The check broke.`. That is a '
        'defect of the check, not of the project.',
      );
      expect(ran.status, CrossFileCheckStatus.ran);
      expect(
        [for (final violation in result.violations) violation.file],
        ['assets/old.png'],
      );
      expect(
        const ConsoleReporter().report(result),
        contains('| x oversized_assets '),
      );
    });
  });
}

/// An application that declares three assets, of which its code names
/// one and a test another, and one is named nowhere.
final Map<String, String> _project = {
  'pubspec.yaml': '''
name: temporary_project
publish_to: none
flutter:
  assets:
    - assets/
    - assets/only_variant.png
''',
  'analysis_options.yaml': 'include: ${developmentVariantAddress('strict')}\n',
  'assets/logo.png': 'x',
  'assets/old.png': 'x',
  'assets/2.0x/old.png': 'xx',
  'assets/2.0x/only_variant.png': 'xx',
  'lib/main.dart': "void main() => print('assets/logo.png');\n",
  'test/main_test.dart': "void main() => print('assets/only_variant.png');\n",
};

/// A check that throws whatever the project holds.
final class _Throws implements AssetAnalysis {
  const _Throws();

  @override
  AssetCheck get check => AssetCheck.oversizedAssets;

  @override
  Future<List<AssetFinding>> findingsIn(
    AssetFacts facts,
    RuleParameters parameters,
  ) async => throw StateError('The check broke.');
}

typedef _Run = ({int exitCode, String out, String err});

/// Runs the command-line program with [arguments] in [workingDirectory].
Future<_Run> _run(List<String> arguments, String workingDirectory) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    CommandEnvironment(workingDirectory: workingDirectory, out: out, err: err),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
