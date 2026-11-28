import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/json_values.dart';
import '../support/results.dart';
import '../support/sarif_structure.dart';
import '../support/violations.dart';

/// What the SARIF reporter writes for [result], decoded.
Map<String, Object?> _written(AssayResult result) =>
    jsonDecode(const SarifReporter().report(result)) as Map<String, Object?>;

/// The one run of [written], a document of the SARIF reporter.
Map<String, Object?> _runOf(Map<String, Object?> written) =>
    jsonObject(jsonList(written['runs']).single);

/// The run that the SARIF reporter writes for [result].
Map<String, Object?> _run(AssayResult result) => _runOf(_written(result));

/// The rule descriptors of [run].
List<Map<String, Object?>> _rulesOf(Map<String, Object?> run) =>
    jsonObjects(jsonObject(jsonObject(run['tool'])['driver'])['rules']);

/// The results of [run].
List<Map<String, Object?>> _resultsOf(Map<String, Object?> run) =>
    jsonObjects(run['results']);

/// The one invocation of [run].
Map<String, Object?> _invocationOf(Map<String, Object?> run) =>
    jsonObject(jsonList(run['invocations']).single);

/// A result with a compile error, a blocking violation of a rule of assay,
/// an advisory one, a blocking one of an SDK lint without a how-to-fix
/// text, and a second violation of the first rule.
AssayResult _resultOfEveryKind() => ResultParts(
  files: [judged('lib/a.dart'), notJudged('lib/broken.dart')],
  compileErrors: [compileErrorIn('lib/broken.dart')],
  violations: [
    violationIn('lib/a.dart'),
    advisoryIn('lib/a.dart'),
    violationIn(
      'lib/a.dart',
      line: 50,
      of: const Reported(
        rule: 'unawaited_futures',
        source: ViolationSource.sdk,
        message: 'Missing an await.',
        howToFix: '',
      ),
    ),
    violationIn('lib/a.dart', line: 60),
  ],
).result;

void main() {
  group('the SARIF reporter', () {
    test('writes a result with nothing to report as a document of version '
        '2.1.0 with one run, which names the tool and has no rule and no '
        'result', () {
      final text = const SarifReporter().report(
        ResultParts(files: [judged('lib/a.dart')]).result,
      );

      expect(text, '''
{
  "\$schema": "https://docs.oasis-open.org/sarif/sarif/v2.1.0/errata01/os/schemas/sarif-schema-2.1.0.json",
  "version": "2.1.0",
  "runs": [
    {
      "tool": {
        "driver": {
          "name": "assay",
          "version": "$assayVersion",
          "rules": []
        }
      },
      "invocations": [
        {
          "executionSuccessful": true
        }
      ],
      "columnKind": "utf16CodeUnits",
      "results": []
    }
  ]
}
''');
      expect(sarifMismatches(jsonDecode(text)), isEmpty);
    });

    final run = _run(_resultOfEveryKind());

    test('writes each violated rule once as a rule descriptor, in the '
        'order in which the result first names it: its name, its tier and '
        'its source as properties, the level of its tier, and the address '
        'of its documentation page for a rule of assay', () {
      expect(_rulesOf(run), [
        {
          'id': 'avoid_dynamic',
          'helpUri': 'https://assay-docs.vercel.app/rules/avoid_dynamic',
          'defaultConfiguration': {'level': 'error'},
          'properties': {'tier': 'blocking', 'source': 'assay'},
        },
        {
          'id': 'max_function_length',
          'helpUri': 'https://assay-docs.vercel.app/rules/max_function_length',
          'defaultConfiguration': {'level': 'note'},
          'properties': {'tier': 'advisory', 'source': 'assay'},
        },
        {
          'id': 'unawaited_futures',
          'defaultConfiguration': {'level': 'error'},
          'properties': {'tier': 'blocking', 'source': 'sdk'},
        },
      ]);
    });

    test('gives no documentation address to what is no rule of assay: an '
        'SDK lint and a cross-file check have no page among the rules', () {
      final rules = _rulesOf(
        _run(
          ResultParts(
            files: [judged('lib/a.dart')],
            violations: [
              violationIn(
                'lib/a.dart',
                of: const Reported(
                  rule: 'unused_local_variable',
                  source: ViolationSource.sdk,
                ),
              ),
              crossFileIn('lib/a.dart'),
            ],
          ).result,
        ),
      );

      expect(
        [for (final rule in rules) (rule['id'], rule.containsKey('helpUri'))],
        [('unused_local_variable', false), ('unused_code', false)],
      );
    });

    test('writes a violation as a result with its rule and the place of '
        'the rule among the descriptors, its message and how-to-fix text, '
        'its file relative to the root of the sources, its range and its '
        'fingerprint', () {
      expect(_resultsOf(run)[1], {
        'ruleId': 'avoid_dynamic',
        'ruleIndex': 0,
        'level': 'error',
        'message': {'text': 'The type is dynamic.\nName the type.'},
        'locations': [
          {
            'physicalLocation': {
              'artifactLocation': {
                'uri': 'lib/a.dart',
                'uriBaseId': '%SRCROOT%',
              },
              'region': {
                'startLine': 12,
                'startColumn': 9,
                'endLine': 12,
                'endColumn': 16,
              },
            },
          },
        ],
        'partialFingerprints': {
          'assayFingerprint/v1': violationIn(
            'lib/a.dart',
          ).fingerprint.published,
        },
      });
    });

    test('gives a compile error and a violation of a blocking rule the '
        'level error, and a violation of an advisory rule the level '
        'note', () {
      expect(
        [
          for (final result in _resultsOf(run))
            (result['ruleId'], result['level']),
        ],
        [
          ('invalid_assignment', 'error'),
          ('avoid_dynamic', 'error'),
          ('max_function_length', 'note'),
          ('unawaited_futures', 'error'),
          ('avoid_dynamic', 'error'),
        ],
      );
    });

    test('points each violation at the descriptor of its rule', () {
      final rules = _rulesOf(run);

      for (final result in _resultsOf(run).skip(1)) {
        expect(rules[jsonInt(result['ruleIndex'])]['id'], result['ruleId']);
      }
    });

    test('writes the message alone where a violation has no how-to-fix '
        'text', () {
      expect(_resultsOf(run)[3]['message'], {'text': 'Missing an await.'});
    });

    test('writes a compile error as a result under its code, at its place, '
        'with no descriptor, since it is no rule, and no fingerprint', () {
      expect(_resultsOf(run).first, {
        'ruleId': 'invalid_assignment',
        'level': 'error',
        'message': {
          'text': "A value of type 'String' can't be assigned to 'int'.",
        },
        'locations': [
          {
            'physicalLocation': {
              'artifactLocation': {
                'uri': 'lib/broken.dart',
                'uriBaseId': '%SRCROOT%',
              },
              'region': {
                'startLine': 3,
                'startColumn': 15,
                'endLine': 3,
                'endColumn': 19,
              },
            },
          },
        ],
      });
      expect([
        for (final rule in _rulesOf(run)) rule['id'],
      ], isNot(contains('invalid_assignment')));
    });

    test('says that the run succeeded when the configuration is in order, '
        'also when the judgement fails', () {
      expect(_resultOfEveryKind().verdict, Verdict.fail);
      expect(_invocationOf(run), {'executionSuccessful': true});
    });

    test('says that the run did not succeed when the configuration is in '
        'error, and gives each configuration error as a notification on '
        'the configuration of the tool, so that a document of a project '
        'on which nothing was judged does not read as a clean one', () {
      final invocation = _invocationOf(
        _run(
          const ResultParts(
            configurationErrors: [
              ResultConfigurationError(
                file: 'analysis_options.yaml',
                key: 'assay.rules.avoid_dynamic.max',
                message:
                    'The rule `avoid_dynamic` has no rule parameter named '
                    '`max`.',
              ),
              ResultConfigurationError(
                file: 'options/shared.yaml',
                key: null,
                message: 'The options file is not a map.',
              ),
            ],
          ).result,
        ),
      );

      expect(invocation, {
        'executionSuccessful': false,
        'toolConfigurationNotifications': [
          {
            'level': 'error',
            'message': {
              'text':
                  'analysis_options.yaml: assay.rules.avoid_dynamic.max: '
                  'The rule `avoid_dynamic` has no rule parameter named '
                  '`max`.',
            },
          },
          {
            'level': 'error',
            'message': {
              'text': 'options/shared.yaml: The options file is not a map.',
            },
          },
        ],
      });
    });

    test('leaves out a violation that a suppression hides', () {
      final result = resultWithEverything();

      expect(result.hiddenViolations, hasLength(1));
      expect(
        _resultsOf(_run(result)),
        hasLength(result.compileErrors.length + result.violations.length),
      );
    });

    test('writes a path as a relative address with forward slashes, and '
        'writes the characters an address does not take as their percent '
        'codes', () {
      String addressOf(String file) {
        final result = _resultsOf(
          _run(
            ResultParts(
              files: [judged(file)],
              violations: [violationIn(file)],
            ).result,
          ),
        ).single;
        final location = jsonObject(jsonList(result['locations']).single);
        final physical = jsonObject(location['physicalLocation']);
        return jsonText(jsonObject(physical['artifactLocation'])['uri']);
      }

      expect(addressOf('lib/src/deep/a.dart'), 'lib/src/deep/a.dart');
      expect(
        addressOf('lib/my file #1 100%?.dart'),
        'lib/my%20file%20%231%20100%25%3F.dart',
      );
      expect(addressOf('a:b/c "d".dart'), 'a%3Ab/c%20%22d%22.dart');
    });

    test('writes a backslash and a percent sign of a file name as their '
        'percent codes: neither is a separator or the start of a code in '
        'a path of a result, and the address names the same file', () {
      String addressOf(String file) => jsonEncode(
        _run(
          ResultParts(
            files: [judged(file)],
            violations: [violationIn(file)],
          ).result,
        ),
      ).split('"uri":"').last.split('"').first;

      for (final file in [r'lib/back\slash#?.dart', 'lib/a%20b.dart']) {
        final address = addressOf(file);

        expect(Uri.parse(address).pathSegments, file.split('/'));
      }
      expect(
        addressOf(r'lib/back\slash#?.dart'),
        'lib/back%5Cslash%23%3F.dart',
      );
      expect(addressOf('lib/a%20b.dart'), 'lib/a%2520b.dart');
    });

    test('escapes a message, a rule and a path as JSON requires, so that '
        'quotes, a backslash and line breaks break nothing', () {
      const message = 'The text "a\\b" spans\ntwo lines,\r\nand has a tab\t.';
      const rule = 'a "rule"\nof another tool';
      final result = ResultParts(
        files: [judged('lib/a "quoted" file.dart')],
        violations: [
          violationIn(
            'lib/a "quoted" file.dart',
            of: const Reported(
              rule: rule,
              source: ViolationSource.sdk,
              message: message,
              howToFix: '',
            ),
          ),
        ],
      ).result;
      final text = const SarifReporter().report(result);

      expect(
        text,
        contains(
          r'"text": "The text \"a\\b\" spans\ntwo lines,\r\nand has a '
          r'tab\t."',
        ),
      );
      final written = jsonDecode(text) as Map<String, Object?>;
      expect(sarifMismatches(written), isEmpty);
      final only = _resultsOf(_runOf(written)).single;
      expect(only['message'], {'text': message});
      expect(only['ruleId'], rule);
      expect(_rulesOf(_runOf(written)).single['id'], rule);
    });
  });

  group('the SARIF reporter, for a violation with related places,', () {
    final results = _resultsOf(_run(resultWithRelatedPlaces()));

    test('writes them as the related locations of its result, after its '
        'location, each with an id of its own counted from one, its file and '
        'its range as a location has them, and the text another copy', () {
      expect(results.first.keys.take(6), [
        'ruleId',
        'ruleIndex',
        'level',
        'message',
        'locations',
        'relatedLocations',
      ]);
      expect(results.first['relatedLocations'], [
        {
          'id': 1,
          'physicalLocation': {
            'artifactLocation': {'uri': 'lib/b.dart', 'uriBaseId': '%SRCROOT%'},
            'region': {
              'startLine': 20,
              'startColumn': 1,
              'endLine': 31,
              'endColumn': 4,
            },
          },
          'message': {'text': 'another copy'},
        },
        {
          'id': 2,
          'physicalLocation': {
            'artifactLocation': {'uri': 'lib/c.dart', 'uriBaseId': '%SRCROOT%'},
            'region': {
              'startLine': 3,
              'startColumn': 1,
              'endLine': 14,
              'endColumn': 4,
            },
          },
          'message': {'text': 'another copy'},
        },
      ]);
    });

    test('counts the ids of each result from one again', () {
      expect(
        [
          for (final location in jsonObjects(results[1]['relatedLocations']))
            location['id'],
        ],
        [1],
      );
    });

    test('writes no related locations for a violation that has none', () {
      expect(results.last, isNot(contains('relatedLocations')));
      for (final result in _resultsOf(_run(_resultOfEveryKind()))) {
        expect(result, isNot(contains('relatedLocations')));
      }
    });

    test('writes the path of a related place as it writes that of a '
        'location, as a relative address with its characters coded', () {
      final related = _resultsOf(
        _run(
          ResultParts(
            files: [judged('lib/a.dart')],
            violations: [
              duplicatedIn(
                'lib/a.dart',
                copies: [placeIn(r'lib/my copy #1 100%\.dart')],
              ),
            ],
          ).result,
        ),
      ).single;
      final location = jsonObject(jsonList(related['relatedLocations']).single);
      final physical = jsonObject(location['physicalLocation']);

      expect(
        jsonObject(physical['artifactLocation'])['uri'],
        'lib/my%20copy%20%231%20100%25%5C.dart',
      );
    });
  });

  group('the SARIF reporter, for a result judged against a baseline,', () {
    test('says of each violation whether the baseline knows it, in the '
        'words of the format: unchanged for a known one and new for any '
        'other, and writes every one of them', () {
      expect(
        [
          for (final result in _resultsOf(_run(resultAgainstBaseline())))
            (result['ruleId'], result['level'], result['baselineState']),
        ],
        [
          ('avoid_dynamic', 'error', 'new'),
          ('avoid_dynamic', 'error', 'unchanged'),
          ('max_function_length', 'note', 'unchanged'),
        ],
      );
    });

    test('says it of every violation of the project judgement of the '
        'gate', () {
      expect(
        [
          for (final result in _resultsOf(
            _run(gateResultAgainstBaseline(ResultScope.project)),
          ))
            (result['ruleId'], result['baselineState']),
        ],
        [
          ('avoid_dynamic', 'unchanged'),
          ('avoid_dynamic', 'new'),
          ('unused_code', 'unchanged'),
        ],
      );
    });

    test('says nothing of a violation of a rule on a change, where the '
        'baseline does not apply to a changed file, and says it of a '
        'result of a cross-file check, where it does', () {
      expect(
        [
          for (final result in _resultsOf(
            _run(gateResultAgainstBaseline(ResultScope.changed)),
          ))
            (result['ruleId'], result['baselineState']),
        ],
        [
          ('avoid_dynamic', null),
          ('avoid_dynamic', null),
          ('unused_code', 'unchanged'),
        ],
      );
    });

    test('says nothing of a violation where no baseline was consulted', () {
      for (final result in _resultsOf(_run(_resultOfEveryKind()))) {
        expect(result, isNot(contains('baselineState')));
      }
    });
  });

  group('what the SARIF reporter writes passes the check of the structure '
      'of a SARIF document', () {
    final results = {
      'for a result with nothing to report': const ResultParts().result,
      'for a result with a compile error and violations of every kind':
          _resultOfEveryKind(),
      'for a result with at least one of everything a result can hold':
          resultWithEverything(),
      'for a result of a check against a baseline': resultAgainstBaseline(),
      'for the project judgement of the gate against a baseline':
          gateResultAgainstBaseline(ResultScope.project),
      'for the judgement of the gate on a change': gateResultAgainstBaseline(
        ResultScope.changed,
      ),
      'for a result with violations that have related places':
          resultWithRelatedPlaces(),
      'for a result with violations of rules of security':
          resultWithSecurityClasses(),
    };
    for (final MapEntry(key: name, value: result) in results.entries) {
      test(name, () {
        expect(sarifMismatches(_written(result)), isEmpty);
      });
    }
  });

  group('the check of the structure of a SARIF document', () {
    final valid = _written(_resultOfEveryKind());

    /// A copy of the valid document that [change] has changed.
    Map<String, Object?> changed(
      void Function(Map<String, Object?> document) change,
    ) {
      final copy = jsonDecode(jsonEncode(valid)) as Map<String, Object?>;
      change(copy);
      return copy;
    }

    /// A copy of the valid document whose second result, which is that of
    /// a violation, [change] has changed.
    Map<String, Object?> withResult(
      void Function(Map<String, Object?> result) change,
    ) => changed((document) => change(_resultsOf(_runOf(document))[1]));

    /// The one location of [result].
    Map<String, Object?> physicalLocationOf(Map<String, Object?> result) {
      final location = jsonObject(jsonList(result['locations']).single);
      return jsonObject(location['physicalLocation']);
    }

    test('refuses a level, a baseline state and a version the format does '
        'not have', () {
      expect(
        sarifMismatches(withResult((result) => result['level'] = 'blocking')),
        [contains('results[1].level: is none of')],
      );
      expect(
        sarifMismatches(
          withResult((result) => result['baselineState'] = 'known'),
        ),
        [contains('results[1].baselineState: is none of')],
      );
      expect(sarifMismatches({...valid, 'version': '2.0.0'}), [
        r'$.version: is not "2.1.0"',
      ]);
    });

    test('refuses a document without its runs, with no run and with more '
        'than one', () {
      expect(sarifMismatches({...valid}..remove('runs')), [
        r'$: has no `runs`',
      ]);
      expect(sarifMismatches({...valid, 'runs': <Object?>[]}), [
        r'$.runs: has fewer than 1 elements',
      ]);
      expect(
        sarifMismatches(
          changed((document) {
            final runs = jsonList(document['runs']);
            runs.add(runs.single);
          }),
        ),
        [r'$.runs: has more than 1 elements'],
      );
    });

    test('refuses a tool without its driver, and a driver without its '
        'name or its rule descriptors', () {
      Map<String, Object?> toolOf(Map<String, Object?> document) =>
          jsonObject(_runOf(document)['tool']);

      expect(sarifMismatches(changed((document) => toolOf(document).clear())), [
        contains('tool: has no `driver`'),
      ]);
      for (final field in ['name', 'rules']) {
        expect(
          sarifMismatches(
            changed(
              (document) =>
                  jsonObject(toolOf(document)['driver']).remove(field),
            ),
          ),
          [contains('tool.driver: has no `$field`')],
        );
      }
    });

    test('refuses a rule descriptor without its id, without the level of '
        'its tier or with a tier assay does not have, and two descriptors '
        'for one rule', () {
      Map<String, Object?> withDescriptor(
        void Function(Map<String, Object?> descriptor) change,
      ) => changed((document) => change(_rulesOf(_runOf(document))[1]));

      expect(sarifMismatches(withDescriptor((rule) => rule.remove('id'))), [
        contains('rules[1]: has no `id`'),
      ]);
      expect(
        sarifMismatches(
          withDescriptor(
            (rule) => jsonObject(rule['defaultConfiguration']).remove('level'),
          ),
        ),
        [contains('rules[1].defaultConfiguration: has no `level`')],
      );
      expect(
        sarifMismatches(
          withDescriptor(
            (rule) => jsonObject(rule['properties'])['tier'] = 'error',
          ),
        ),
        [contains('rules[1].properties.tier: is none of')],
      );
      expect(
        sarifMismatches(
          changed((document) {
            final rules = _rulesOf(_runOf(document));
            rules.add(rules.first);
          }),
        ),
        [
          contains(
            'rules[3].id: names the rule `avoid_dynamic`, which another '
            'descriptor names',
          ),
        ],
      );
    });

    test('refuses a result without its rule, its level, its message or '
        'the text of it, and a field the reporter does not write', () {
      for (final field in ['ruleId', 'level', 'message']) {
        expect(sarifMismatches(withResult((result) => result.remove(field))), [
          contains('results[1]: has no `$field`'),
        ]);
      }
      expect(
        sarifMismatches(
          withResult((result) => result['message'] = <String, Object?>{}),
        ),
        [contains('results[1].message: has no `text`')],
      );
      expect(
        sarifMismatches(withResult((result) => result['tier'] = 'blocking')),
        [contains('results[1]: has the field `tier`, which is not described')],
      );
    });

    test('refuses a result without its location, a location without its '
        'file or its region, a line that is not counted from one, and an '
        'address of a file that is none', () {
      expect(
        sarifMismatches(withResult((result) => result.remove('locations'))),
        [contains('results[1]: has no `locations`')],
      );
      expect(
        sarifMismatches(
          withResult((result) => result['locations'] = <Object?>[]),
        ),
        [contains('results[1].locations: has fewer than 1 elements')],
      );
      for (final field in ['artifactLocation', 'region']) {
        expect(
          sarifMismatches(
            withResult((result) => physicalLocationOf(result).remove(field)),
          ),
          [contains('physicalLocation: has no `$field`')],
        );
      }
      expect(
        sarifMismatches(
          withResult(
            (result) =>
                jsonObject(physicalLocationOf(result)['region'])['startLine'] =
                    0,
          ),
        ),
        [contains('region.startLine: is less than 1')],
      );
      expect(
        sarifMismatches(
          withResult(
            (result) => jsonObject(
              physicalLocationOf(result)['artifactLocation'],
            )['uri'] = 'lib/my file.dart',
          ),
        ),
        [contains('artifactLocation.uri: is not an address or a relative one')],
      );
    });

    test('refuses a result of a rule without its fingerprint, with a '
        'fingerprint that is no digest, and with a place that is not that '
        'of the descriptor of its rule', () {
      expect(
        sarifMismatches(
          withResult((result) => result.remove('partialFingerprints')),
        ),
        [contains('results[1]: has no `partialFingerprints`')],
      );
      expect(
        sarifMismatches(
          withResult(
            (result) => result['partialFingerprints'] = <String, Object?>{},
          ),
        ),
        [contains('partialFingerprints: has no `assayFingerprint/v1`')],
      );
      for (final (fingerprint, said) in [
        (7, 'is not of type string'),
        ('a1b2', 'does not match'),
      ]) {
        expect(
          sarifMismatches(
            withResult(
              (result) => result['partialFingerprints'] = {
                'assayFingerprint/v1': fingerprint,
              },
            ),
          ),
          [contains('partialFingerprints.assayFingerprint/v1: $said')],
        );
      }
      expect(
        sarifMismatches(withResult((result) => result['ruleIndex'] = '0')),
        [contains('results[1].ruleIndex: is not of type integer')],
      );
      for (final place in [1, 3]) {
        expect(
          sarifMismatches(withResult((result) => result['ruleIndex'] = place)),
          [
            contains(
              'results[1].ruleIndex: is not the place of a descriptor of '
              '`avoid_dynamic`',
            ),
          ],
        );
      }
    });

    test('refuses related locations with no element, a related location '
        'without its id, its location or its text, two of one result with '
        'the same id, and one whose region is not of lines and columns', () {
      final valid = _written(resultWithRelatedPlaces());
      Map<String, Object?> withRelated(
        void Function(List<Map<String, Object?>> related) change,
      ) {
        final copy = jsonDecode(jsonEncode(valid)) as Map<String, Object?>;
        change(jsonObjects(_resultsOf(_runOf(copy)).first['relatedLocations']));
        return copy;
      }

      expect(sarifMismatches(valid), isEmpty);
      expect(sarifMismatches(withRelated((related) => related.clear())), [
        contains('results[0].relatedLocations: has fewer than 1 elements'),
      ]);
      for (final field in ['id', 'physicalLocation', 'message']) {
        expect(
          sarifMismatches(
            withRelated((related) => related.first.remove(field)),
          ),
          [contains('relatedLocations[0]: has no `$field`')],
        );
      }
      expect(
        sarifMismatches(withRelated((related) => related.first['id'] = -1)),
        [contains('relatedLocations[0].id: is less than 0')],
      );
      expect(
        sarifMismatches(withRelated((related) => related.last['id'] = 1)),
        [
          r'$.runs[0].results[0].relatedLocations[1].id: is 1, the id of '
              'another related location of the result',
        ],
      );
      expect(
        sarifMismatches(
          withRelated(
            (related) => jsonObject(
              jsonObject(related.first['physicalLocation'])['region'],
            ).remove('endColumn'),
          ),
        ),
        [
          r'$.runs[0].results[0].relatedLocations[0].physicalLocation.region: '
              'does not hold startLine, startColumn, endLine, endColumn',
        ],
      );
    });

    test('refuses an address of a documentation page that is none', () {
      expect(
        sarifMismatches(
          changed(
            (document) =>
                _rulesOf(_runOf(document)).first['helpUri'] = 'not an address',
          ),
        ),
        [contains('rules[0].helpUri: is not an address')],
      );
    });

    test('refuses an invocation that does not say whether the run '
        'succeeded, one that did not succeed and names no configuration '
        'error, one that succeeded and names one, and a configuration '
        'error without its text', () {
      Map<String, Object?> withInvocation(
        void Function(Map<String, Object?> invocation) change,
      ) => changed((document) => change(_invocationOf(_runOf(document))));
      const notification = {
        'level': 'error',
        'message': {'text': 'The options file is not a map.'},
      };

      expect(
        sarifMismatches(
          withInvocation(
            (invocation) => invocation.remove('executionSuccessful'),
          ),
        ),
        [contains('invocations[0]: has no `executionSuccessful`')],
      );
      expect(
        sarifMismatches(
          withInvocation(
            (invocation) => invocation['executionSuccessful'] = false,
          ),
        ),
        [
          contains(
            'invocations[0]: did not succeed and has no '
            '`toolConfigurationNotifications`',
          ),
        ],
      );
      expect(
        sarifMismatches(
          withInvocation(
            (invocation) =>
                invocation['toolConfigurationNotifications'] = [notification],
          ),
        ),
        [
          contains(
            'invocations[0]: succeeded and has '
            '`toolConfigurationNotifications`',
          ),
        ],
      );
      expect(
        sarifMismatches(
          withInvocation(
            (invocation) => invocation
              ..['executionSuccessful'] = false
              ..['toolConfigurationNotifications'] = [
                {'level': 'error', 'message': <String, Object?>{}},
              ],
          ),
        ),
        [contains('toolConfigurationNotifications[0].message: has no `text`')],
      );
      expect(
        sarifMismatches(
          withInvocation(
            (invocation) => invocation
              ..['executionSuccessful'] = false
              ..['toolConfigurationNotifications'] = [notification],
          ),
        ),
        isEmpty,
      );
    });
  });
}
