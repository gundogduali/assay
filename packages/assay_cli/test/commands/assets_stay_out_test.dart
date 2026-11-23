/// The asset checks report and never judge: on a project whose assets give
/// a result of each check, `gate` in both scopes, the baseline commands
/// and `check` neither report an asset result nor record one. Only
/// `assets` runs the asset checks.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/configuration_marks.dart';
import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

/// The names of the asset checks, which no output of a command but
/// `assets` holds.
const _assetChecks = [
  'unused_assets',
  'oversized_assets',
  'missing_asset_variants',
];

/// An application in no repository with a blocking violation of a rule of
/// assay in `lib/violating.dart`, which its entry point imports and calls
/// with a value that may be null, so that the cross-file checks find
/// nothing, and assets that give a result of each asset check: a JSON file
/// that no Dart source names, an image over the limit of its resolution,
/// and an image without its 3.0x variant in a directory that uses
/// resolution variants. The application is not published, since the asset
/// checks judge no asset of a package that can be.
Future<String> _project() => temporaryProject({
  'pubspec.yaml':
      'name: temporary_project\n'
      'publish_to: none\n'
      'flutter:\n'
      '  assets:\n'
      '    - assets/\n',
  'analysis_options.yaml': adoptsCore,
  'lib/violating.dart': assertion,
  'lib/main.dart':
      "import 'violating.dart';\n"
      '\n'
      "void main() => print(['assets/big.png', 'assets/icon.png', "
      'lengthOf(null)]);\n',
  'assets/old.json': '{}',
  'assets/big.png': 'x' * 500001,
  'assets/icon.png': 'x',
  'assets/2.0x/icon.png': 'xx',
  'assets/2.0x/big.png': 'xx',
  'assets/3.0x/big.png': 'xxx',
});

/// The violations of the JSON result [out], each as
/// `<source> <rule> <file>`.
List<String> _violationsIn(String out) => [
  for (final violation in jsonObjects(
    jsonObject(jsonDecode(out))['violations'],
  ))
    '${violation['source']} ${violation['rule']} ${violation['file']}',
];

/// Matches a text that names no asset check and no declared asset.
Matcher get _namesNoAsset => allOf([
  for (final check in _assetChecks) isNot(contains(check)),
  isNot(contains('assets/')),
]);

void main() {
  late String root;

  setUp(() async {
    root = await _project();
  });

  test('the project gives a result of each asset check to assets', () async {
    final run = await runProgram(root, ['assets', '--reporter', 'json']);

    expect(run.exitCode, 0);
    expect(_violationsIn(run.out), [
      'assets oversized_assets assets/big.png',
      'assets missing_asset_variants assets/icon.png',
      'assets unused_assets assets/old.json',
    ]);
  });

  test('the project judgement of the gate carries no asset result, in its '
      'result, its message and its full report', () async {
    final run = await runGate(root, ['--reporter', 'json']);

    expect(run.exitCode, 1);
    expect(
      _violationsIn(run.out),
      everyElement(startsWith('assay avoid_non_null_assertion ')),
    );
    expect(run.result?.containsKey('assetChecks'), isFalse);
    expect(messageOf(run.result).text, _namesNoAsset);
    expect(
      fullReportOf(root, '.dart_tool/assay/reports/gate-project.txt'),
      _namesNoAsset,
    );
  });

  test('the gate at turn end carries no asset result, in a turn that added '
      'an image and changed a Dart file', () async {
    File(p.join(root, 'assets', 'added.png')).writeAsStringSync('x' * 600000);
    File(p.join(root, 'lib', 'main.dart')).writeAsStringSync(
      "import 'violating.dart';\n"
      '\n'
      "void main() => print(['assets/big.png', lengthOf(null)]);\n",
    );
    recordFileTouch(
      projectRoot: root,
      touch: FileTouch(
        session: 'abc123',
        file: p.join(root, 'lib', 'main.dart'),
        change: const FileWritten(existedBefore: true),
      ),
      means: ObservationMeans(
        configurationMark: markOf(root),
        now: () => theDayOfTheGate,
        git: hermeticGit,
      ),
    );

    final run = await runGate(root, [
      '--scope',
      'changed',
      '--reporter',
      'json',
      '--session',
      'abc123',
    ]);

    expect(run.exitCode, 0);
    expect(run.result?['scope'], 'changed');
    expect(filesOf(run.result), ['lib/main.dart judged changed']);
    expect(_violationsIn(run.out), isEmpty);
    expect(run.result?.containsKey('assetChecks'), isFalse);
    expect(messageOf(run.result).text, _namesNoAsset);
  });

  test('baseline update, with --add and without it, records no asset '
      'result, and check reports none', () async {
    final added = await runProgram(root, ['baseline', 'update', '--add']);
    final baselineFile = File(p.join(root, Baseline.fileName));
    final afterAdd = baselineFile.readAsStringSync();
    final updated = await runProgram(root, ['baseline', 'update']);
    final check = await runProgram(root, [
      'check',
      '--no-baseline',
      '--reporter',
      'json',
    ]);

    expect(added.exitCode, 0);
    expect(Baseline.parse(afterAdd).entries.map((entry) => entry.rule), [
      'avoid_non_null_assertion',
    ]);
    expect(afterAdd, _namesNoAsset);
    expect(updated.exitCode, 0);
    expect(baselineFile.readAsStringSync(), afterAdd);
    expect(check.exitCode, 1);
    expect(_violationsIn(check.out), [
      'assay avoid_non_null_assertion lib/violating.dart',
    ]);
  });
}
