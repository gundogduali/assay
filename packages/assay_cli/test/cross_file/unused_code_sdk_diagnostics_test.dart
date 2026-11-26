/// The warnings of the analyzer that the cross-file check `unused_code`
/// leaves its results to, `unused_element` and `unused_field`, held against
/// the real standard analysis command of the SDK that runs the tests, on
/// the fixture project `unused_code_sdk_project`, which adopts no preset,
/// loads no plugin and holds a declaration of each form the check reports,
/// one to a line.
///
/// What the check says of the forms the analyzer reports, and of the uses
/// the analyzer counts, is checked here on every SDK the tests run on:
/// the check leaves out exactly the results at whose place, the start of
/// the declaration's name, the standard analysis reports one of the two
/// warnings, the one the kind of the declaration names.
///
/// It is slow: it starts the standard analysis command.
@Tags(['slow'])
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixture_copy.dart';
import '../support/hosts.dart';

/// The one result that the check keeps where the analyzer of 3.11 reports
/// it as well: a constructor that a mixin application forwards, which the
/// analyzer counts as used through the forwarding constructor only from
/// 3.12 on. The check keeps it on every release.
const _keptWhereOnly312Counts = 'constructor `Forwarded._throughMixin`';

/// The configuration of [project] with `unused_code` on and nothing else
/// of assay's, read from no preset, and with the severities that the
/// options of [project] give: the project has no preset, so that the
/// standard analysis runs no plugin.
Configuration _withUnusedCodeOn(Project project) {
  final read = project.readConfiguration(ruleRegistry);
  return Configuration(
    optionsFile: read.optionsFile,
    preset: null,
    ruleMapFile: null,
    exclude: const ConfiguredValue([], null),
    analyzerExclude: read.analyzerExclude,
    rules: const [],
    crossFileChecks: [
      for (final check in CrossFileCheck.values)
        CrossFileCheckConfiguration(
          check: check,
          parameterValues: {
            ...CrossFileCheckConfiguration.byDefault(check).parameterValues,
            RuleParameterSchema.enabled.name: ConfiguredValue(
              check == CrossFileCheck.unusedCode,
              null,
            ),
          },
        ),
    ],
    assetChecks: const [],
    projectFileChecks: const [],
    errors: const [],
    sdkLints: read.sdkLints,
    analyzerErrors: read.analyzerErrors,
  );
}

/// Each result of `unused_code` in [result] by its place, the file, the
/// line and the column joined by colons, with the kind and the name of the
/// declaration it names.
Map<String, String> _byPlace(AssayResult result) => {
  for (final violation in result.violations)
    '${violation.file}:${violation.range.startLine}:'
        '${violation.range.startColumn}': violation.message
        .replaceFirst('Nothing in the project refers to the ', '')
        .replaceAll(RegExp(r'\.$'), ''),
};

/// The warning that reports the declaration [named], by its kind.
String _warningOf(String named) =>
    named.startsWith('field ') || named.startsWith('enum value ')
    ? 'unused_field'
    : 'unused_element';

void main() {
  group('the warnings of the analyzer that unused_code leaves its results '
      'to, on a fixture project with the real standard analysis command of '
      'the SDK that runs the tests,', () {
    late Map<String, String> all;
    late Map<String, String> kept;
    late List<String> analyzed;

    setUpAll(() async {
      final root = await copyOfFixture('unused_code_sdk_project');
      final project = Project(root);
      try {
        final configuration = _withUnusedCodeOn(project);
        all = _byPlace(
          await CrossFileChecks(
            Engine(rules: ruleRegistry, sdk: null),
          ).run(project, configuration),
        );
        kept = _byPlace(
          await CrossFileChecks(
            Engine(rules: ruleRegistry),
          ).run(project, configuration),
        );
      } finally {
        await project.dispose();
      }
      analyzed = (await runAnalysisCommandAt(root)).diagnostics;
    });

    test('are held against a fixture every file of which compiles, with '
        'results the check leaves and results it keeps', () {
      expect(
        analyzed.where((diagnostic) => diagnostic.startsWith('ERROR ')),
        isEmpty,
      );
      expect(kept, isNotEmpty);
      expect(all.length, greaterThan(kept.length));
    });

    test('are reported by the standard analysis at the place of each '
        'result that the check leaves to them, and at the place of no '
        'other', () {
      // `<severity> <code> <file>:<line>:<column>`, without the severity.
      final reportedAt = {
        for (final diagnostic in analyzed)
          diagnostic.substring(diagnostic.indexOf(' ') + 1),
      };
      final before312 = !SdkRelease.running.hasReached(const SdkRelease(3, 12));
      for (final MapEntry(key: place, value: named) in all.entries) {
        final left = !kept.containsKey(place);
        final reported = reportedAt.contains('${_warningOf(named)} $place');
        final unusedElsewhere =
            reportedAt.contains('unused_element $place') ||
            reportedAt.contains('unused_field $place');

        expect(
          reported,
          left || (before312 && named == _keptWhereOnly312Counts),
          reason: '$named at $place on ${SdkRelease.running}',
        );
        expect(unusedElsewhere, reported, reason: '$named at $place');
      }
    });
  });
}
