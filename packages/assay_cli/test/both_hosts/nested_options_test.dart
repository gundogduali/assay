/// Both hosts on a fixture project with nested options files: assay's
/// engine through `check`, and the analyzer host through the standard
/// analysis command.
///
/// Nested options files cannot configure assay, and here the two
/// hosts differ. assay's engine finds the files of a project itself and
/// judges each by the root options file. The analyzer applies its own
/// exclusions and the rule map of the plugin by the options file nearest to
/// a file, before assay's plugin is asked anything: it does not analyze a
/// file that a nested options file excludes, and it runs no rule of assay
/// below a nested options file that does not carry the rule map.
///
/// These tests are slow: the analysis server compiles assay's plugin on
/// first use.
@Tags(['slow'])
library;

import 'package:test/test.dart';

import '../support/hosts.dart';

void main() {
  group('on a fixture project with a nested options file that excludes its '
      'directory from analysis, and one that tries to switch a rule off for '
      'its directory,', () {
    late CheckRun checked;
    late AnalysisRun analyzed;

    setUpAll(() async {
      checked = await checkFixture('nested_options_project');
      analyzed = await analyzeFixture('nested_options_project');
    });

    test("assay's engine judges every file with the rules of the root "
        'options file, and fails', () {
      expect(checked.violations, [
        'avoid_non_null_assertion lib/control.dart:1:35',
        'avoid_dynamic lib/excluded/hidden.dart:2:9',
        'avoid_non_null_assertion lib/excluded/hidden.dart:3:14',
        'avoid_dynamic lib/tuned/tuned.dart:2:9',
        'avoid_non_null_assertion lib/tuned/tuned.dart:3:14',
      ]);
      expect(checked.result['summary'], containsPair('filesJudged', 3));
      expect(checked.result['config'], containsPair('rulesOff', isEmpty));
      expect(checked.exitCode, 1);
    });

    // The documented difference between the two hosts on nested options
    // files. Do not "fix" this test: the analyzer applies a nested options
    // file itself, before assay sees a file, and a plugin cannot change
    // that. The test above states the half of assay's engine on the same
    // files.
    test('the analyzer host reports the violation beside the root options '
        'file only: nothing in the directory a nested options file '
        'excludes, and nothing below a nested options file without the '
        'rule map', () {
      expect(analyzed.diagnostics, [
        'WARNING avoid_non_null_assertion lib/control.dart:1:35',
      ]);
      expect(analyzed.exitCode, isNot(0));
    });
  });
}
