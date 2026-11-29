/// The end-to-end matrix of the program on a package that does not use
/// Flutter and can be published: both hosts under each preset, the
/// cross-file checks, the asset checks, the project judgement, `init` and a
/// program whose version differs from the project's. See
/// `../support/matrix_runs.dart` for what the matrix is and how its files
/// share the program and the analysis servers.
///
/// The package holds classes named like Flutter's that are not Flutter's and
/// do what the rules for Flutter code report; neither host reports them,
/// and the asset checks find nothing to judge. The places of the violations
/// are read off the fixture's source by hand.
///
/// It is slow, and needs the network: the activation and the analysis
/// server fetch the packages the program and the plugin depend on.
@Tags(['slow', 'end_to_end'])
library;

import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../support/fixtures.dart';
import '../support/matrix_project.dart';
import '../support/matrix_runs.dart';
import '../support/throwaway_repository.dart';

const _fixture = 'matrix_package';

/// What the standard analysis command reports in the package under each
/// preset, as `<SEVERITY> <code> <file>:<line>:<column>`: a blocking rule
/// for any Dart code under core, an advisory one under recommended, and
/// under strict an advisory rule that waits there, a function over its
/// tighter limit and an SDK lint that only strict switches on. Nothing of
/// the rules and lints for Flutter code.
const _analyzed = {
  'core': {'WARNING avoid_non_null_assertion lib/src/labels.dart:4:35'},
  'recommended': {
    'WARNING avoid_non_null_assertion lib/src/labels.dart:4:35',
    'INFO avoid_global_mutable_state lib/src/labels.dart:19:8',
  },
  'strict': {
    'INFO always_use_package_imports lib/src/labels.dart:1:8',
    'WARNING avoid_non_null_assertion lib/src/labels.dart:4:35',
    'INFO no_magic_number lib/src/labels.dart:7:65',
    'INFO max_parameters lib/src/labels.dart:10:8',
    'INFO avoid_global_mutable_state lib/src/labels.dart:19:8',
  },
};

/// The results of the cross-file checks that judge code, one of each, in
/// the order of the files. The package localizes nothing, so `unused_l10n`
/// has nothing to report.
const _ofTheCrossFileChecks = [
  'unnecessary_nullable lib/src/internal.dart:2:44',
  'unused_code lib/src/internal.dart:6:8',
  'unused_files lib/src/orphan.dart:1:1',
];

/// The version that a copy of `assay_lints` states, which is not the
/// program's.
const _otherVersion = '0.0.1';

void main() {
  final runs = MatrixRuns(_fixture);

  test('the fixture package does not use Flutter, can be published, has '
      'assay_lints, by path, as its one development dependency and no other '
      'dependency, and adopts the development variant of the recommended '
      'preset', () {
    final root = fixtureProject(_fixture);
    final pubspec =
        loadYaml(File(p.join(root, 'pubspec.yaml')).readAsStringSync())
            as YamlMap;

    expect(pubspec.keys, isNot(contains('publish_to')));
    expect(pubspec['version'], isA<String>());
    expect(pubspec['dev_dependencies'], {
      'assay_lints': {'path': '../../../../assay_lints'},
    });
    expect(pubspec.keys, isNot(contains('dependencies')));
    expect(pubspec.keys, isNot(contains('flutter')));
    expect(loadYaml(File(p.join(root, optionsFile)).readAsStringSync()), {
      'include': '../../../../../development_variants/recommended.yaml',
    });
  });

  group('the package, with the real program and the real standard analysis '
      'command:', () {
    test('under each of the three presets, the standard analysis command '
        'reports what the preset adds and nothing of the rules and lints '
        'for Flutter code, and check reports the same violations of the '
        'rules of assay, by rule, file, line and column', () async {
      final project = await runs.setUpProject();
      final options = project.read(optionsFile);

      for (final MapEntry(key: preset, value: diagnostics)
          in _analyzed.entries) {
        project.write(optionsFile, adopting(options, preset));
        final analyzed = await runs.analyze(project, preset);
        final checked = await runs.assay(project, [
          'check',
          '--reporter',
          'json',
        ]);

        expect(analyzed.diagnostics.toSet(), diagnostics, reason: preset);
        expect(violationsOf(checked).toSet(), ofAssay(analyzed));
        expect(checked.exitCode, 1, reason: '$preset: ${checked.err}');
      }
    });

    test('`cross-file` runs the five checks and reports one result of each '
        'check that judges code but duplicated_code, which finds no copy; '
        '`assets` finds no asset and reports nothing; both exit with '
        '0', () async {
      final project = await runs.setUpProject();

      final crossFile = await runs.assay(project, [
        'cross-file',
        '--reporter',
        'json',
      ]);
      final assets = await runs.assay(project, [
        'assets',
        '--reporter',
        'json',
      ]);

      expect(crossFile.exitCode, 0, reason: crossFile.err);
      expect(violationsOf(crossFile), _ofTheCrossFileChecks);
      expect(
        resultOf(crossFile)['crossFileChecks'],
        containsPair('checks', [
          for (final analysis in crossFileAnalyses)
            {'name': analysis.check.key, 'status': 'ran'},
        ]),
      );
      expect(assets.exitCode, 0, reason: assets.err);
      expect(assets.err, isEmpty);
      expect(violationsOf(assets), isEmpty);
      expect(
        resultOf(assets)['assetChecks'],
        allOf(
          containsPair('assetsDeclared', 0),
          containsPair('checks', [
            for (final check in AssetCheck.values)
              {'name': check.key, 'status': 'ran'},
          ]),
        ),
      );
    });

    test('`gate --scope project` judges the package with both engines and '
        'the cross-file checks, and fails on the one blocking violation '
        'alone; the results of the cross-file checks follow those of the '
        'files', () async {
      final project = await runs.setUpProject();

      final judged = await runs.assay(project, [
        'gate',
        '--scope',
        'project',
        '--reporter',
        'json',
      ]);

      expect(judged.exitCode, 1, reason: judged.err);
      expect(resultOf(judged), containsPair('verdict', 'fail'));
      expect(
        resultOf(judged),
        containsPair('failedBecause', ['blocking_violation']),
      );
      expect(violationsOf(judged), [
        'avoid_non_null_assertion lib/src/labels.dart:4:35',
        'avoid_global_mutable_state lib/src/labels.dart:19:8',
        ..._ofTheCrossFileChecks,
      ]);
    });

    test('`init --preset strict` adopts the strict preset in a package that '
        'has no options file, and `config` then reads it', () async {
      final project = await runs.setUpProject();
      File(p.join(project.root, optionsFile)).deleteSync();

      // The shipped preset that init writes is only read here, by assay's
      // own engine: nothing starts an analysis server on it.
      final init = await runs.timed(
        'assay init --preset strict',
        () => project.program.run([
          'init',
          '--preset',
          'strict',
        ], workingDirectory: project.root),
      );
      final config = await runs.timed(
        'assay config',
        () => project.program.run(['config'], workingDirectory: project.root),
      );

      expect(init.exitCode, 0, reason: init.err);
      expect(init.out, contains('\n| analysis_options.yaml  created '));
      expect(
        project.read(optionsFile),
        'include: package:assay_lints/strict.yaml\n',
      );
      expect(config.exitCode, 0, reason: config.err);
      expect(config.out, startsWith('+- assay config ---'));
      expect(config.out, contains('\n| Preset    strict '));
    });

    test('a package that resolves an assay_lints of another version than '
        "the program's is warned of on standard error by check, which "
        'judges as it does without the difference, and config prints both '
        'versions', () async {
      final project = await runs.setUpProject();
      final agreeing = await runs.assay(project, [
        'check',
        '--reporter',
        'json',
      ]);
      _resolveAssayLintsOf(project.root, version: _otherVersion);

      final differing = await runs.assay(project, [
        'check',
        '--reporter',
        'json',
      ]);
      final config = await runs.assay(project, ['config']);

      const warning =
          'warning: this program is assay_cli $assayVersion and the project '
          'resolves assay_lints $_otherVersion, so the editor and the command '
          'line can disagree. Run `dart pub global activate assay_cli '
          '$_otherVersion` to bring them into line.\n';
      expect(agreeing.err, isEmpty);
      expect(differing.err, warning);
      expect(differing.exitCode, agreeing.exitCode);
      expect(resultOf(differing)['verdict'], resultOf(agreeing)['verdict']);
      expect(violationsOf(differing), violationsOf(agreeing));
      expect(config.exitCode, 0, reason: config.err);
      expect(
        config.out,
        contains(
          '| Versions  assay_cli $assayVersion != assay_lints '
          '$_otherVersion  !  ',
        ),
      );
      expect(config.err, warning);
    });
  });
}

/// Makes the project at [root] resolve a copy of the `assay_lints` package
/// of this workspace that states [version], and resolves it again.
void _resolveAssayLintsOf(String root, {required String version}) {
  final copy = p.join(temporaryDirectory(), 'assay_lints');
  final source = presetPackageRoot();
  for (final file in Directory(source).listSync(recursive: true)) {
    final path = p.relative(file.path, from: source);
    if (file is! File || p.split(path).first == '.dart_tool') continue;
    final target = File(p.join(copy, path))..parent.createSync(recursive: true);
    file.copySync(target.path);
  }
  final pubspec = File(p.join(copy, 'pubspec.yaml'));
  pubspec.writeAsStringSync(
    pubspec.readAsStringSync().replaceFirst(
      RegExp(r'^version: .*$', multiLine: true),
      'version: $version',
    ),
  );
  final project = File(p.join(root, 'pubspec.yaml'));
  project.writeAsStringSync(
    project.readAsStringSync().replaceFirst(source, copy),
  );
  if (!project.readAsStringSync().contains(copy)) {
    fail('The pubspec of the project takes assay_lints from elsewhere.');
  }
  // The copy depends on nothing, so it resolves without the network.
  final resolution = Process.runSync(Platform.resolvedExecutable, [
    'pub',
    'get',
    '--offline',
  ], workingDirectory: root);
  if (resolution.exitCode != 0) {
    fail('The project did not resolve again:\n${resolution.stderr}');
  }
}
