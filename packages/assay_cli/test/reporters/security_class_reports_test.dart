import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/json_values.dart';
import '../support/results.dart';
import '../support/sarif_structure.dart';

/// The rule descriptors of the one run of [written], a document of the
/// SARIF reporter.
List<Map<String, Object?>> _rulesOf(Map<String, Object?> written) {
  final run = jsonObject(jsonList(written['runs']).single);
  return jsonObjects(jsonObject(jsonObject(run['tool'])['driver'])['rules']);
}

/// The results of the one run of [written], a document of the SARIF
/// reporter.
List<Map<String, Object?>> _resultsOf(Map<String, Object?> written) =>
    jsonObjects(jsonObject(jsonList(written['runs']).single)['results']);

/// What the SARIF reporter writes for [result], decoded.
Map<String, Object?> _written(AssayResult result) =>
    jsonDecode(const SarifReporter().report(result)) as Map<String, Object?>;

void main() {
  group('the SARIF reporter, for a rule of security,', () {
    final written = _written(resultWithSecurityClasses());
    final rules = _rulesOf(written);

    test('writes the tags of its security class and its severity with one '
        'decimal, as a string, as properties of its descriptor after its '
        'tier and its source', () {
      expect(rules.first, {
        'id': 'certificate_check_switched_off',
        'helpUri':
            'https://assay-docs.vercel.app/rules/certificate_check_switched_off',
        'defaultConfiguration': {'level': 'error'},
        'properties': {
          'tier': 'blocking',
          'source': 'assay',
          'tags': [
            'security',
            'external/cwe/cwe-295',
            'external/owasp-mobile-2024/m5',
          ],
          'security-severity': '8.1',
        },
      });
      expect(jsonObject(rules.first['properties']).keys, [
        'tier',
        'source',
        'tags',
        'security-severity',
      ]);
    });

    test('keeps the level of its tier: an advisory rule of security is a '
        'note', () {
      final weakRandom = rules.firstWhere(
        (rule) => rule['id'] == 'weak_random_for_secret',
      );

      expect(weakRandom['defaultConfiguration'], {'level': 'note'});
      expect(weakRandom['properties'], {
        'tier': 'advisory',
        'source': 'assay',
        'tags': [
          'security',
          'external/cwe/cwe-338',
          'external/owasp-mobile-2024/m10',
        ],
        'security-severity': '5.9',
      });
    });

    test('writes one descriptor for the rule, whatever the number of its '
        'violations, and nothing of the class in its results', () {
      expect(rules.map((rule) => rule['id']), [
        'certificate_check_switched_off',
        'max_function_length',
        'unawaited_futures',
        'weak_random_for_secret',
        'unused_code',
        'unused_assets',
      ]);
      expect(
        _resultsOf(written).map((result) => result.keys.join(' ')).toSet(),
        {'ruleId ruleIndex level message locations partialFingerprints'},
      );
    });

    test('writes every other descriptor as it is without any security '
        'class: a rule of assay without one, an SDK lint, a cross-file '
        'check and an asset check', () {
      final plain = {
        for (final rule in _rulesOf(
          _written(resultWithSecurityClasses(withoutClasses: true)),
        ))
          rule['id']: jsonEncode(rule),
      };
      final withClasses = {
        for (final rule in rules) rule['id']: jsonEncode(rule),
      };

      expect(withClasses.keys, plain.keys);
      for (final rule in [
        'max_function_length',
        'unawaited_futures',
        'unused_code',
        'unused_assets',
      ]) {
        expect(withClasses[rule], plain[rule], reason: rule);
        expect(withClasses[rule], isNot(contains('security')), reason: rule);
      }
    });

    test('writes a document that passes the check of the structure of a '
        'SARIF document', () {
      expect(sarifMismatches(written), isEmpty);
    });
  });

  group('every other reporter of a judgement', () {
    final reporters = <String, Reporter>{
      'the console reporter': const ConsoleReporter(),
      'the JSON reporter': const JsonReporter(),
      'the GitHub reporter': const GithubReporter(),
      'the GitLab reporter': const GitlabReporter(),
      'the Markdown reporter': const MarkdownReporter(),
    };
    for (final MapEntry(key: name, value: reporter) in reporters.entries) {
      test('writes nothing of a security class: $name writes a result with '
          'rules of security as it writes it without', () {
        expect(
          reporter.report(resultWithSecurityClasses()),
          reporter.report(resultWithSecurityClasses(withoutClasses: true)),
        );
      });
    }
  });

  group('the check of the structure of a SARIF document, for a rule of '
      'security,', () {
    final valid = _written(resultWithSecurityClasses());

    /// A copy of the valid document in which [change] has changed the
    /// properties of the descriptor of its first rule, a rule of security.
    Map<String, Object?> withProperties(
      void Function(Map<String, Object?> properties) change,
    ) {
      final copy = jsonDecode(jsonEncode(valid)) as Map<String, Object?>;
      change(jsonObject(_rulesOf(copy).first['properties']));
      return copy;
    }

    const place = r'$.runs[0].tool.driver.rules[0].properties';

    test('refuses a severity that is no tenth from 0.1 to 10.0 written with '
        'one decimal, or that is not a string', () {
      for (final severity in ['0.0', '10.1', '8', '8.15', ' 8.1', 'high']) {
        expect(
          sarifMismatches(
            withProperties(
              (properties) => properties['security-severity'] = severity,
            ),
          ),
          [startsWith('$place.security-severity: ')],
          reason: severity,
        );
      }
      expect(
        sarifMismatches(
          withProperties((properties) => properties['security-severity'] = 8.1),
        ),
        [startsWith('$place.security-severity: ')],
      );
      for (final severity in ['0.1', '7.0', '9.9', '10.0']) {
        expect(
          sarifMismatches(
            withProperties(
              (properties) => properties['security-severity'] = severity,
            ),
          ),
          isEmpty,
          reason: severity,
        );
      }
    });

    test('refuses tags that are no texts, and no tags', () {
      expect(
        sarifMismatches(
          withProperties((properties) => properties['tags'] = ['security', 1]),
        ),
        [startsWith('$place.tags[1]: ')],
      );
      expect(
        sarifMismatches(
          withProperties((properties) => properties['tags'] = <Object?>[]),
        ),
        [startsWith('$place.tags: ')],
      );
    });

    test('refuses a severity without the tag `security`, a severity without '
        'tags, and tags without a severity', () {
      expect(
        sarifMismatches(
          withProperties(
            (properties) => properties['tags'] = ['external/cwe/cwe-295'],
          ),
        ),
        ['$place: has a `security-severity` but not the tag `security`'],
      );
      expect(
        sarifMismatches(
          withProperties((properties) => properties.remove('tags')),
        ),
        ['$place: has a `security-severity` but not the tag `security`'],
      );
      expect(
        sarifMismatches(
          withProperties(
            (properties) => properties.remove('security-severity'),
          ),
        ),
        ['$place: has `tags` but no `security-severity`'],
      );
    });
  });
}
