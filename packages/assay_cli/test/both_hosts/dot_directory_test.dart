/// Both hosts on a fixture project with Dart files in directories whose name
/// starts with a dot: assay's engine through `check`, and the analyzer host
/// through the standard analysis command.
///
/// Inside a source directory the two hosts differ. assay's engine finds the
/// files of a project itself and judges a file in `lib/.impl` like any
/// other, because another file can import it. The analyzer does not analyze
/// a file whose name, or the name of a directory above it, starts with a
/// dot, so assay's plugin is never asked about it.
///
/// Directly under the project root the two hosts agree. A directory there
/// whose name starts with a dot, such as the local history of an editor in
/// `.history`, is no source directory of the project, and neither host
/// judges it.
///
/// These tests are slow: the analysis server compiles assay's plugin on
/// first use.
@Tags(['slow'])
library;

import 'package:test/test.dart';

import '../support/hosts.dart';

void main() {
  group('on a fixture project with a Dart file in a directory whose name '
      'starts with a dot,', () {
    late CheckRun checked;
    late AnalysisRun analyzed;

    setUpAll(() async {
      checked = await checkFixture('dot_directory_project');
      analyzed = await analyzeFixture('dot_directory_project');
    });

    test("assay's engine judges the file like any other, and fails", () {
      expect(checked.violations, [
        'avoid_dynamic lib/.impl/hidden.dart:2:9',
        'avoid_non_null_assertion lib/.impl/hidden.dart:3:14',
        'avoid_non_null_assertion lib/main.dart:3:35',
      ]);
      expect(checked.result['summary'], containsPair('filesJudged', 2));
      expect(checked.exitCode, 1);
    });

    test('neither host judges the file in a directory directly under the '
        'project root whose name starts with a dot', () {
      const inHistory = '.history/lib/main_20261120.dart';

      expect(
        checked.result['files'],
        isNot(contains(containsPair('path', inHistory))),
      );
      expect(checked.violations, isNot(contains(contains(inHistory))));
      expect(analyzed.diagnostics, isNot(contains(contains(inHistory))));
    });

    // The documented difference between the two hosts on what a leading dot
    // hides. Do not "fix" this test: the analyzer leaves such a file out of
    // its analysis itself, and a plugin cannot change that. The test above
    // states the half of assay's engine on the same files.
    test('the analyzer host reports the violation in the file that imports '
        'it only: nothing in the directory whose name starts with a '
        'dot', () {
      expect(analyzed.diagnostics, [
        'WARNING avoid_non_null_assertion lib/main.dart:3:35',
      ]);
      expect(analyzed.exitCode, isNot(0));
    });
  });
}
