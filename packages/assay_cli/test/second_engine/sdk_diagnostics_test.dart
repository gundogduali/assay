/// The diagnostics of the SDK that rules of assay leave their places to,
/// held against the real standard analysis command of the SDK that runs
/// the tests, on a fixture project with no preset and no plugin that holds
/// the forms those rules report, one to a line.
///
/// What a rule says of its diagnostic, the release that first reports it
/// and the forms it leaves out, is checked here on every SDK the tests run
/// on: on an SDK from that release on, assay's engine leaves out exactly
/// the violations at whose line the standard analysis reports the
/// diagnostic; on an earlier one, it leaves out none and the analysis
/// reports the diagnostic nowhere.
///
/// It is slow: it starts the standard analysis command.
@Tags(['slow'])
library;

import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixture_copy.dart';
import '../support/hosts.dart';

/// The rules of assay that leave their places to a diagnostic of the SDK.
final List<Rule> _leavingToSdk = [
  for (final rule in ruleRegistry.rules)
    if (rule.reportedBySdk != null) rule,
];

/// Each violation of [violations] as `<rule> <file>:<line>`, the place a
/// diagnostic of the SDK is held against.
List<String> _lines(Iterable<ResultViolation> violations) => [
  for (final violation in violations)
    '${violation.rule} ${violation.file}:${violation.range.startLine}',
];

/// The configuration of [project] with the rules [rules] on and nothing
/// else of assay's, read from no preset, and with the SDK lints and the
/// severities that the options of [project] give: the project has no
/// preset, so that the standard analysis runs no plugin.
Configuration _withRulesOn(List<Rule> rules, Project project) {
  final read = project.readConfiguration(RuleRegistry(rules));
  return Configuration(
    optionsFile: read.optionsFile,
    preset: null,
    ruleMapFile: null,
    exclude: const ConfiguredValue([], null),
    analyzerExclude: read.analyzerExclude,
    rules: [
      for (final rule in rules)
        RuleConfiguration(
          name: rule.name,
          state: const ConfiguredValue(RuleState.on, null),
          parameters: RuleParameters(rule.parameterSchema),
          parameterValues: const {},
        ),
    ],
    crossFileChecks: const [],
    assetChecks: const [],
    projectFileChecks: const [],
    errors: const [],
    sdkLints: read.sdkLints,
    analyzerErrors: read.analyzerErrors,
  );
}

void main() {
  group('the diagnostics of the SDK that rules of assay leave their places '
      'to, on a fixture project with the real standard analysis command '
      'of the SDK that runs the tests,', () {
    late List<ResultViolation> all;
    late List<ResultViolation> kept;
    late List<String> analyzed;

    setUpAll(() async {
      final root = await copyOfFixture('sdk_diagnostics_project');
      // URIs with a scheme and with an absolute path name the copy where it
      // is, which only the test knows.
      final state = '${p.toUri(root).path}/lib/src//state.dart';
      File(p.join(root, 'bin', 'absolute.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          "import '$state';\n\nvoid main() => print(counter);\n",
        );
      File(p.join(root, 'bin', 'scheme.dart')).writeAsStringSync(
        "import 'file://$state';\n\nvoid main() => print(counter);\n",
      );
      final project = Project(root);
      try {
        final rules = RuleRegistry(_leavingToSdk);
        final configuration = _withRulesOn(_leavingToSdk, project);
        all = (await Engine(
          rules: rules,
          sdk: null,
        ).judge(project, configuration)).violations;
        kept = (await Engine(
          rules: rules,
        ).judge(project, configuration)).violations;
      } finally {
        await project.dispose();
      }
      analyzed = (await runAnalysisCommandAt(root)).diagnostics;
    });

    test('are held against a fixture every file of which compiles, with '
        'violations of each rule that leaves its places to one', () {
      expect(
        analyzed.where((diagnostic) => diagnostic.startsWith('ERROR ')),
        isEmpty,
      );
      for (final rule in _leavingToSdk) {
        expect(
          all.where((violation) => violation.rule == rule.name),
          isNotEmpty,
          reason: rule.name,
        );
      }
    });

    test('are reported by the standard analysis at the line of each '
        'violation that the engine leaves to them, and at the line of no '
        'other, from the release each rule names on', () {
      final reportedAt = {
        for (final diagnostic in analyzed)
          // `<severity> <code> <file>:<line>:<column>`, without the column.
          diagnostic
              .substring(diagnostic.indexOf(' ') + 1)
              .replaceFirst(RegExp(r':\d+$'), ''),
      };
      final keptLines = _lines(kept).toSet();
      for (final rule in _leavingToSdk) {
        final diagnostic = rule.reportedBySdk;
        if (diagnostic == null) continue;
        final reports = SdkRelease.running.hasReached(diagnostic.since);
        for (final violation in all.where((one) => one.rule == rule.name)) {
          final place = '${violation.file}:${violation.range.startLine}';
          final line = '${rule.name} $place';
          final left = !keptLines.contains(line);

          expect(
            reportedAt.contains('${diagnostic.code} $place'),
            left,
            reason: '$line, ${diagnostic.code} on ${SdkRelease.running}',
          );
          if (!reports) expect(left, isFalse, reason: line);
        }
      }
    });
  });
}
