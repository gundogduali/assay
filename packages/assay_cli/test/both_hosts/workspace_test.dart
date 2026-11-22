/// Both hosts on a fixture pub workspace: assay's engine through `check`,
/// and the analyzer host through the standard analysis command, each run at
/// the workspace root.
///
/// The workspace has one options file, at its root, which adopts the
/// recommended preset. The preset leaves `no_magic_number` silent in the
/// test directories of a package, by path globs such as `test/**`. Every
/// member package has a test directory of its own, and the same number
/// stands in a file under `lib` and in a file under `test` of each.
///
/// These tests are slow: the analysis server compiles assay's plugin on
/// first use.
@Tags(['slow'])
library;

import 'package:test/test.dart';

import '../support/hosts.dart';

void main() {
  group('on a fixture pub workspace whose one options file, at the '
      'workspace root, adopts the recommended preset,', () {
    late CheckRun checked;
    late AnalysisRun analyzed;

    setUpAll(() async {
      analyzed = await analyzeFixture('workspace_project');
      checked = await checkFixture('workspace_project');
    });

    test("assay's engine is silent for no_magic_number in the test "
        'directory of each member package, and reports the same number '
        'under lib beside it', () {
      expect(checked.violations, [
        'no_magic_number packages/first/lib/first.dart:1:34',
        'no_magic_number packages/second/lib/second.dart:1:26',
      ]);
      expect(checked.result['summary'], containsPair('filesJudged', 4));
    });

    test('the analyzer host reports the same places and no other', () {
      expect(analyzed.diagnostics, [
        'INFO no_magic_number packages/first/lib/first.dart:1:34',
        'INFO no_magic_number packages/second/lib/second.dart:1:26',
      ]);
    });
  });
}
