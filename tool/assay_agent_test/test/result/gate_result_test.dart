/// How the agent plugin reads the JSON result of `assay gate`: the fields
/// of its schema, a field it does not know let be, and a result it cannot
/// rely on refused with what is wrong.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/files.dart';
import '../support/json_values.dart';

/// The result of a state of the message tests, decoded.
Map<String, Object?> _decoded(String state) => jsonObject(
  jsonDecode(
    File(
      pathIn(
        Directory.current.path,
        'test/goldens/messages/$state.result.json',
      ),
    ).readAsStringSync(),
  ),
);

/// [fields] with the field at [path] set to [value], or taken out where
/// [value] is [_absent].
Map<String, Object?> _with(
  Map<String, Object?> fields,
  List<Object> path,
  Object? value,
) {
  final copy = jsonObject(jsonDecode(jsonEncode(fields)));
  Object? place = copy;
  for (final step in path.take(path.length - 1)) {
    place = switch ((place, step)) {
      (final Map<String, Object?> map, final String key) => map[key],
      (final List<Object?> list, final int index) => list[index],
      _ => fail('No step $step in $place'),
    };
  }
  final last = path.last;
  switch (place) {
    case final Map<String, Object?> map when identical(value, _absent):
      map.remove(last);
    case final Map<String, Object?> map:
      map[last as String] = value;
    default:
      fail('Not an object at $path');
  }
  return copy;
}

const _absent = Object();

Matcher _refusedWith(String message) => throwsA(
  isA<ResultFormatException>().having((it) => it.message, 'message', message),
);

void main() {
  group('the result of the gate', () {
    test('holds the fields of the schema that the plugin reads', () {
      final result = GateResult.of(_decoded('compile_errors_first'));

      expect(result.verdict, Verdict.fail);
      expect(result.failedBecause, [
        FailureReason.blockingViolation,
        FailureReason.compileError,
      ]);
      expect(result.scope, ResultScope.changed);
      expect(result.summary.filesNotJudged, 1);
      expect(result.packagesNotFetched, isFalse);
      expect(
        [for (final file in result.files) file.path],
        ['lib/broken.dart', 'lib/changing.dart'],
      );
      expect(result.files.first.notJudgedBecause, ['compile_error']);
      expect(result.compileErrors.single.range.startColumn, 10);
      final violation = result.violations.single;
      expect(violation.rule, 'avoid_non_null_assertion');
      expect(violation.source, ViolationSource.assay);
      expect(violation.tier, Tier.blocking);
      expect(violation.fingerprint, hasLength(64));
      expect(violation.inMark, isFalse);
      expect(result.change?.files.map((file) => file.path), [
        'lib/broken.dart',
        'lib/changing.dart',
      ]);
      expect(result.crossFilePass, CrossFilePass.ran);
      expect(result.notes, isNotEmpty);
      expect(result.reportPath, '.dart_tool/assay/reports/gate-changed.txt');
    });

    test('holds the new suppressions, the growth of the baseline and the '
        'configuration changes', () {
      final suppressions = GateResult.of(_decoded('new_suppressions'));
      final growth = GateResult.of(_decoded('baseline_growth'));
      final news = GateResult.of(_decoded('pass_with_news'));

      expect(
        [
          for (final added in suppressions.newSuppressions)
            (added.file, added.line, added.scope, added.justified),
        ],
        containsAll([
          ('lib/changing.dart', 1, SuppressionScope.line, false),
          ('lib/clean.dart', 4, SuppressionScope.file, false),
        ]),
      );
      expect(growth.baselineGrowth.single.addedIn, 1);
      expect(growth.growthRecords.single.at, DateTime.utc(2026, 11, 22, 10));
      expect(news.configurationChanges.single.key, contains('avoid_dynamic'));
      expect(news.configurationChanges.single.before, isTrue);
    });

    test('holds the new coverage-ignore comments, with their count, and a '
        'gate that fails by a condition of the gate', () {
      final ignores = GateResult.of(_decoded('new_coverage_ignores'));
      final condition = GateResult.of(
        _with(
          _decoded('new_coverage_ignores'),
          ['failedBecause'],
          ['gate_condition'],
        ),
      );

      expect(
        [
          for (final added in ignores.newCoverageIgnores)
            (added.file, added.line, added.column, added.kind),
        ],
        [
          ('lib/logging.dart', 1, 39, CoverageIgnoreKind.line),
          ('lib/logging.dart', 3, 1, CoverageIgnoreKind.start),
          ('lib/logging.dart', 5, 1, CoverageIgnoreKind.end),
        ],
      );
      expect(ignores.newCoverageIgnores.first.identity, hasLength(64));
      expect(ignores.summary.newCoverageIgnores, 3);
      expect(condition.failedBecause, [FailureReason.gateCondition]);
    });

    test('holds a gate that fails by a ceiling on duplication, which the '
        'gate judges only where it is asked to, and tells the agent to meet '
        'the gate conditions', () {
      final ceiling = _with(
        _with(
          _with(
            _decoded('new_coverage_ignores'),
            ['failedBecause'],
            ['gate_condition'],
          ),
          ['verdict'],
          'fail',
        ),
        ['conditions'],
        [
          {
            'metric': 'duplication',
            'on': 'new_lines',
            'least': null,
            'most': 3,
            'value': 23.1,
            'status': 'failed',
            'why': null,
          },
        ],
      );
      final withDuplication = _with(
        ceiling,
        ['duplication'],
        {
          'minTokens': 100,
          'minLines': 10,
          'files': [
            {
              'path': 'lib/logging.dart',
              'codeLines': 26,
              'duplicatedLines': 6,
              'regions': 1,
              'newCodeLines': 26,
              'newDuplicatedLines': 6,
            },
          ],
          'total': {'codeLines': 26, 'duplicatedLines': 6, 'percent': 23.1},
          'newLines': {'codeLines': 26, 'duplicatedLines': 6, 'percent': 23.1},
          'blocks': 1,
        },
      );

      final result = GateResult.of(withDuplication);
      final (:message, delivered: _) = composeGateMessage(result, .empty);

      expect(result.failedBecause, [FailureReason.gateCondition]);
      expect(message.text, contains('meet the gate conditions'));
    });

    test('holds a gate that fails by an advisory violation, where the '
        'project sets assay.gate.fail_on_advisory, and tells the agent to '
        'fix the advisory violations, with the blocking ones where both '
        'fail', () {
      final advisory = GateResult.of(_decoded('advisory_violations_fail'));
      final both = GateResult.of(
        _with(
          _decoded('advisory_violations_fail'),
          ['failedBecause'],
          ['blocking_violation', 'advisory_violation'],
        ),
      );

      expect(advisory.failedBecause, [FailureReason.advisoryViolation]);
      expect(
        composeGateMessage(advisory, .empty).message.text.split('\n')[1],
        'Next: fix the advisory violations. The gate judges again when the '
        'turn ends.',
      );
      expect(
        composeGateMessage(both, .empty).message.text.split('\n')[1],
        'Next: fix the blocking and the advisory violations. The gate judges '
        'again when the turn ends.',
      );
    });

    test('lets a field be that it does not know, as a later release of the '
        'same schema may add one', () {
      final more = _with(
        _decoded('blocking_violations'),
        ['extra'],
        {
          'any': [1, 2],
        },
      );
      final violationMore = _with(more, ['violations', 0, 'extra'], 'x');

      expect(GateResult.of(violationMore).violations, hasLength(4));
    });

    test('reads a summary that counts the results of the project-file '
        'checks, which every result of the program holds, and a violation '
        'of their source, a whole-project result as one of a cross-file '
        'check is', () {
      final decoded = _decoded('blocking_violations');
      final counted = _with(decoded, ['summary', 'projectFile'], 1);
      final result = GateResult.of(
        _with(counted, ['violations', 0, 'source'], 'project_file'),
      );

      expect(result.summary.blocking, 4);
      expect(result.violations.first.source, ViolationSource.projectFile);
      expect(ViolationSource.projectFile.isWholeProject, isTrue);
      expect(ViolationSource.crossFile.isWholeProject, isTrue);
      expect(
        [
          for (final source in ViolationSource.values)
            if (!source.isWholeProject) source.key,
        ],
        ['assay', 'sdk', 'assets'],
      );
    });

    test('refuses a violation of a source it does not know, and names the '
        'sources it knows', () {
      expect(
        () => GateResult.of(
          _with(_decoded('blocking_violations'), [
            'violations',
            0,
            'source',
          ], 'build_file'),
        ),
        _refusedWith(
          '`violations[0].source` is `build_file`, which is none of '
          '`assay`, `sdk`, `cross_file`, `assets`, `project_file`.',
        ),
      );
    });

    test('takes a change that is not named, and a file whose content is not '
        'known', () {
      final unnamed = _with(_decoded('blocking_violations'), ['change'], null);
      final unknown = _with(_decoded('blocking_violations'), [
        'change',
        'files',
        0,
        'sha256',
      ], null);

      expect(GateResult.of(unnamed).change, isNull);
      expect(GateResult.of(unknown).change?.files.first.sha256, isNull);
    });

    test('is refused where it is of another schema, as one of the version '
        'before, which holds no new coverage-ignore comment', () {
      final older = _with(_decoded('blocking_violations'), [
        'schema',
      ], 'assay.result/2');

      expect(
        () => GateResult.of(older),
        _refusedWith(
          'The result is of the schema `assay.result/2`; the agent plugin '
          'reads `assay.result/3`.',
        ),
      );
    });

    test('is refused where it is not JSON, or not an object', () {
      expect(
        () => GateResult.parse('{"schema": '),
        throwsA(isA<ResultFormatException>()),
      );
      expect(
        () => GateResult.of([]),
        _refusedWith('The result is not an object.'),
      );
    });

    test('is refused where a field it reads is missing or of another kind, '
        'and says which', () {
      final decoded = _decoded('blocking_violations');

      expect(
        () => GateResult.of(_with(decoded, ['report'], _absent)),
        _refusedWith('`report` is missing.'),
      );
      expect(
        () => GateResult.of(_with(decoded, ['newCoverageIgnores'], _absent)),
        _refusedWith('`newCoverageIgnores` is missing.'),
      );
      expect(
        () => GateResult.of(
          _with(_decoded('new_coverage_ignores'), [
            'newCoverageIgnores',
            0,
            'kind',
          ], 'region'),
        ),
        _refusedWith(
          '`newCoverageIgnores[0].kind` is `region`, which is none of '
          '`line`, `start`, `end`, `file`.',
        ),
      );
      expect(
        () => GateResult.of(
          _with(decoded, ['violations', 1, 'range', 'startLine'], '1'),
        ),
        _refusedWith('`violations[1].range.startLine` is not a whole number.'),
      );
      expect(
        () => GateResult.of(_with(decoded, ['violations', 0, 'tier'], 'red')),
        _refusedWith(
          '`violations[0].tier` is `red`, which is none of `blocking`, '
          '`advisory`.',
        ),
      );
      expect(
        () => GateResult.of(
          _with(decoded, ['failedBecause'], ['blocking_violation', 'late']),
        ),
        _refusedWith(
          '`failedBecause[1]` is `late`, which is no way in which the gate '
          'fails.',
        ),
      );
    });
  });
}
