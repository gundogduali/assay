/// Both hosts on the fixture projects that adopt the core preset and tune it
/// under the `assay:` key: what is switched off, tuned or excluded there is
/// so in the standard analysis command and in `check` alike.
///
/// These tests are slow: the analysis server compiles assay's plugin on
/// first use.
@Tags(['slow'])
library;

import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/hosts.dart';

void main() {
  group('both hosts, on a fixture project that switches avoid_dynamic off '
      'under the assay: key,', () {
    late List<String> checked;
    late ({int exitCode, List<String> diagnostics}) analyzed;

    setUpAll(() async {
      checked = (await checkFixture('switched_off_project')).violations;
      analyzed = await analyzeFixture('switched_off_project');
    });

    test('report the same violations, and none of the rule that is switched '
        'off, although the file `lib/switched_off.dart` has one', () {
      const violations = [
        'avoid_non_null_assertion lib/switched_off.dart:3:35',
      ];

      expect(checked, violations);
      expect(_ofAssay(analyzed.diagnostics), [
        for (final violation in violations) 'WARNING $violation',
      ]);
      expect(analyzed.exitCode, isNot(0));
    });

    // Whether a suppression of a rule that is switched off counts as
    // unneeded, as the analysis server of Dart 3.11 answers it: no. The
    // fixture switches on `unnecessary_ignore`, the
    // SDK lint that reports unneeded suppressions. `lib/suppressed.dart`
    // suppresses `assay/avoid_dynamic`, the rule that is switched off, and
    // the lint says nothing about it. The lint is at work: it reports the
    // unneeded suppression of a diagnostic of the analyzer's own in
    // `lib/control.dart`. It reports no suppression that names a rule of a
    // plugin, needed or not.
    test('get no report from the SDK lint for unneeded suppressions about a '
        'suppression of the rule that is switched off (A27)', () {
      expect(
        analyzed.diagnostics
            .where((diagnostic) => !_isOfAssay(diagnostic))
            .toSet(),
        {'INFO unnecessary_ignore lib/control.dart:2:12'},
      );
    });
  });

  group('both hosts, on a fixture project that tunes avoid_dynamic under '
      'the assay: key,', () {
    late List<String> checked;
    late ({int exitCode, List<String> diagnostics}) analyzed;

    setUpAll(() async {
      checked = (await checkFixture('tuned_project')).violations;
      analyzed = await analyzeFixture('tuned_project');
    });

    test('report a map from strings to dynamic values, which the rule '
        'allows by default, because an included options file sets '
        'allow_json_maps to false', () {
      const violation = 'avoid_dynamic lib/json.dart:1:13';

      expect(checked, contains(violation));
      expect(analyzed.diagnostics, contains('WARNING $violation'));
    });

    test("are silent for the rule in the path of the rule's own exclude, "
        'and still report another rule there', () {
      const violations = [
        'avoid_non_null_assertion lib/interop/ffi.dart:3:35',
        'avoid_dynamic lib/json.dart:1:13',
      ];

      expect(checked, violations);
      expect(analyzed.diagnostics, [
        for (final violation in violations) 'WARNING $violation',
      ]);
    });
  });
}

/// The members of [diagnostics] that are violations of a rule of assay. The
/// report of the standard analysis command does not say which plugin a
/// diagnostic came from, so the rule names decide.
List<String> _ofAssay(List<String> diagnostics) => [
  for (final diagnostic in diagnostics)
    if (_isOfAssay(diagnostic)) diagnostic,
];

bool _isOfAssay(String diagnostic) =>
    ruleRegistry.find(diagnostic.split(' ')[1]) != null;
