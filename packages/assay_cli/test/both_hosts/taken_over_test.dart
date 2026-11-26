/// Both hosts on places that two rules report, where one of them takes the
/// other's violation over: one defect at one place is one violation where
/// the rule that takes over judges the file, and the other rule still
/// reports there where it does not.
///
/// These tests are slow: they start the standard analysis command, and the
/// analysis server compiles assay's plugin on first use.
@Tags(['slow'])
library;

import 'dart:io';

import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixture_copy.dart';
import '../support/hosts.dart';

const _options = 'analysis_options.yaml';

/// The rules that take over and those they take over:
/// `incomplete_enum_map_lookup` takes over `avoid_non_null_assertion`,
/// `late_field_never_assigned` takes over `avoid_late`, and
/// `max_cognitive_complexity` takes over `max_cyclomatic_complexity` and
/// `max_nesting_depth`.
const _pairs = {
  'avoid_non_null_assertion',
  'incomplete_enum_map_lookup',
  'avoid_late',
  'late_field_never_assigned',
  'max_cyclomatic_complexity',
  'max_nesting_depth',
  'max_cognitive_complexity',
};

/// What the rules of the pairs report in the fixture project
/// `taken_over_project` under core: every `!`, as the two rules that take
/// over are not on there, and neither rule of the late pair is, nor any of
/// the three limit rules.
const _underCore = {
  'avoid_non_null_assertion lib/lookups.dart:11:47',
  'avoid_non_null_assertion lib/lookups.dart:13:49',
  'avoid_non_null_assertion lib/lookups.dart:13:58',
  'avoid_non_null_assertion lib/lookups.dart:16:50',
};

/// What the two pairs report under recommended and strict: each lookup
/// that `incomplete_enum_map_lookup` reports carries its violation alone,
/// the `!` in a key and the one of a lookup under a condition stay; the
/// field that nothing assigns and something reads carries the violation of
/// `late_field_never_assigned` alone.
const _ofTwoPairs = {
  'incomplete_enum_map_lookup lib/lookups.dart:11:32',
  'incomplete_enum_map_lookup lib/lookups.dart:13:35',
  'avoid_non_null_assertion lib/lookups.dart:13:49',
  'avoid_non_null_assertion lib/lookups.dart:16:50',
  'late_field_never_assigned lib/session.dart:2:15',
  'avoid_late lib/session.dart:3:15',
  'avoid_late lib/session.dart:4:15',
};

/// What the three limit rules report at the function of `lib/complex.dart`
/// under recommended, which holds two of them: its cyclomatic complexity
/// and its nesting depth are over their limits there.
const _limitsUnderRecommended = {
  'max_cyclomatic_complexity lib/complex.dart:2:5',
  'max_nesting_depth lib/complex.dart:2:5',
};

/// What they report there under strict: the function is over the three
/// limits, and the violation of `max_cognitive_complexity` takes over the
/// other two.
const _limitsUnderStrict = {'max_cognitive_complexity lib/complex.dart:2:5'};

/// What they all report under recommended where the project switches the
/// two rules that take over there off: every `!`, every late field, and
/// both limits of the function.
const Set<String> _takersSwitchedOff = {
  ..._underCore,
  'avoid_late lib/session.dart:2:15',
  'avoid_late lib/session.dart:3:15',
  'avoid_late lib/session.dart:4:15',
  ..._limitsUnderRecommended,
};

/// The members of [reported], violations as `<rule> <file>:<line>:<column>`,
/// that are of the rules of the pairs.
Set<String> _ofPairs(Iterable<String> reported) => {
  for (final violation in reported)
    if (_pairs.contains(violation.split(' ').first)) violation,
};

/// The members of [diagnostics] that are violations of a rule of assay,
/// each without its severity.
Set<String> _ofAssay(Iterable<String> diagnostics) => {
  for (final diagnostic in diagnostics)
    if (ruleRegistry.find(diagnostic.split(' ')[1]) != null)
      diagnostic.substring(diagnostic.indexOf(' ') + 1),
};

void main() {
  group('both hosts, on a fixture project with places that two rules '
      'report,', () {
    /// The configurations the copy is judged under, by name: the root
    /// options file of each.
    final configurations = <String, String>{};
    final checked = <String, Set<String>>{};
    final analyzed = <String, Set<String>>{};

    setUpAll(() async {
      final copy = await copyOfFixture('taken_over_project');
      final options = File(p.join(copy, _options));
      final adoptsCore = options.readAsStringSync();
      for (final preset in Preset.values) {
        configurations[preset.name] = adoptsCore.replaceFirst(
          '/core.yaml',
          '/${preset.name}.yaml',
        );
      }
      configurations['switched off'] =
          '${configurations['recommended']}'
          'assay:\n'
          '  rules:\n'
          '    incomplete_enum_map_lookup: {enabled: false}\n'
          '    late_field_never_assigned: {enabled: false}\n';
      for (final MapEntry(key: name, value: text) in configurations.entries) {
        options.writeAsStringSync(text);
        final run = await checkProjectAt(copy);
        expect(run.result['config'], containsPair('errors', isEmpty));
        checked[name] = run.violations.toSet();
        analyzed[name] = _ofAssay(
          (await runAnalysisCommandAt(copy)).diagnostics,
        );
      }
    });

    test('agree on every violation of a rule of assay under each '
        'configuration', () {
      for (final name in configurations.keys) {
        expect(checked[name], analyzed[name], reason: name);
      }
    });

    test('report under core every !, no late field and no limit', () {
      expect(_ofPairs(checked['core'] ?? const {}), _underCore);
      expect(_ofPairs(analyzed['core'] ?? const {}), _underCore);
    });

    test('report under recommended and strict one violation at each place: '
        'that of the rule that takes over where it reports, that of the '
        'other rule elsewhere; the function over the three complexity limits '
        'carries the cyclomatic and the nesting violations under '
        'recommended, and the cognitive one alone under strict', () {
      final expected = {
        'recommended': {..._ofTwoPairs, ..._limitsUnderRecommended},
        'strict': {..._ofTwoPairs, ..._limitsUnderStrict},
      };
      for (final MapEntry(key: name, value: reported) in expected.entries) {
        expect(_ofPairs(checked[name] ?? const {}), reported, reason: name);
        expect(_ofPairs(analyzed[name] ?? const {}), reported, reason: name);
      }
    });

    test('report every ! and every late field where the project switches '
        'the two rules that take over off', () {
      expect(_ofPairs(checked['switched off'] ?? const {}), _takersSwitchedOff);
      expect(
        _ofPairs(analyzed['switched off'] ?? const {}),
        _takersSwitchedOff,
      );
    });
  });
}
