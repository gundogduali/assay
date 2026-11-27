/// What the reporters make of a file that assay could not judge for a
/// reason of its own, under each code assay has for one: a file that is
/// not valid UTF-8, one that cannot be read, a changed file its engine did
/// not judge, a rule that failed while it judged the file, and the pass of
/// the cross-file checks that failed while it read the file.
library;

import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_inputs.dart';
import '../support/json_values.dart';
import '../support/results.dart';
import '../support/violations.dart';

const _message =
    'assay could not judge this file: the rule `breaks` failed while it '
    'judged the file, with `Bad state: The rule broke.` That is a defect of '
    'the rule, not of the file.';

/// A result of `check` with a judged file and a file that is not judged
/// for two reasons under [code].
AssayResult _resultWith(String code) => ResultParts(
  preset: 'core',
  rulesOn: const ['avoid_dynamic'],
  files: [judged('lib/a.dart'), notJudged('lib/failing.dart')],
  compileErrors: [
    for (final message in [_message, 'Another reason.'])
      CompileError.notJudged(
        file: 'lib/failing.dart',
        code: code,
        message: message,
      ),
  ],
  violations: [violationIn('lib/a.dart')],
).result;

/// What [reporter] writes for a result with [code], with a mark in the
/// place of the code and of what is made of it. The console report sets
/// its columns as wide as their widest text, a code among them, so its
/// runs of spaces and of the characters of a frame or a rule count as one.
String _written(Reporter reporter, String code) {
  final written = reporter
      .report(_resultWith(code))
      .replaceAll(code, '<code>')
      .replaceAll(RegExp('"fingerprint": "[0-9a-f]{64}"'), '"fingerprint": ""');
  return reporter is ConsoleReporter
      ? written
            .replaceAll(RegExp(' {2,}'), ' ')
            .replaceAll(RegExp('-{2,}'), '-')
      : written;
}

void main() {
  const reporters = <String, Reporter>{
    'the console reporter': ConsoleReporter(),
    'the full report of the gate': ConsoleReporter.fullReport(),
    'the JSON reporter': JsonReporter(),
    'the SARIF reporter': SarifReporter(),
    'the GitHub reporter': GithubReporter(),
    'the GitLab reporter': GitlabReporter(),
  };

  test('the codes of assay for a file it could not judge are the three of '
      'a file, the one of a rule that failed and the one of the cross-file '
      'pass that failed', () {
    expect(CompileError.codesOfAssay, {
      'file_is_not_utf8',
      'file_cannot_be_read',
      'file_could_not_be_judged',
      'rule_failed',
      'cross_file_pass_failed',
    });
  });

  for (final MapEntry(key: name, value: reporter) in reporters.entries) {
    test('$name writes a file that is not judged alike under each code of '
        'assay, a rule that failed among them', () {
      final written = {
        for (final code in CompileError.codesOfAssay)
          code: _written(reporter, code),
      };

      expect(written.values.toSet(), hasLength(1), reason: '$written');
      expect(written.values.first, contains('<code>'));
    });
  }

  group('a file that is not judged because a rule failed on it', () {
    final result = _resultWith(CompileError.ruleFailed);

    test('fails the judgement like a file that does not compile', () {
      expect(result.failedBecause, [
        FailureReason.blockingViolation,
        FailureReason.compileError,
      ]);
      expect(result.filesNotJudged, 1);
    });

    test('is in the box of the files not judged in the console report, with '
        'each reason below its code, and counts as not judged in the verdict '
        'line', () {
      expect(rowsOfBox(const ConsoleReporter().report(result), 'Not judged'), [
        '   Line  Code',
        '   -----------------',
        'lib/failing.dart  not judged * 2 compile errors',
        'x  1:1   rule_failed',
        '         assay could not judge this file: the rule `breaks` failed '
            'while it judged the file,',
        '         with `Bad state: The rule broke.` That is a defect of the '
            'rule, not of the file.',
        'x  1:1   rule_failed',
        '         Another reason.',
      ]);
      expect(
        const ConsoleReporter().verdict(result),
        'x FAIL  1 blocking * 0 advisory * 1 of 1 file * 1 not judged',
      );
    });

    test('is an entry of the compile errors of the JSON reporter for each '
        'reason, and a file with the status of one that is not judged', () {
      final written = jsonObject(
        jsonDecode(const JsonReporter().report(result)),
      );

      expect(jsonList(written['files']).last, {
        'path': 'lib/failing.dart',
        'changed': false,
        'status': 'not_judged',
        'notJudgedBecause': ['rule_failed'],
      });
      expect(
        [
          for (final error in jsonList(written['compileErrors']))
            (jsonObject(error)['code'], jsonObject(error)['message']),
        ],
        [('rule_failed', _message), ('rule_failed', 'Another reason.')],
      );
      expect(jsonObject(written['summary'])['filesNotJudged'], 1);
    });

    test('is an error under its code in the SARIF reporter, an error '
        'annotation in the GitHub reporter and a blocker in the GitLab '
        'reporter', () {
      final sarif = const SarifReporter().report(result);
      final github = const GithubReporter().report(result);
      final gitlab = jsonList(
        jsonDecode(const GitlabReporter().report(result)),
      );

      expect(
        sarif,
        contains('"ruleId": "rule_failed",\n          "level": "error"'),
      );
      expect(
        github,
        startsWith(
          '::error file=lib/failing.dart,line=1,col=1,title=rule_failed::'
          '$_message\n',
        ),
      );
      expect(
        [
          for (final entry in gitlab.take(2))
            (jsonObject(entry)['check_name'], jsonObject(entry)['severity']),
        ],
        [('rule_failed', 'blocker'), ('rule_failed', 'blocker')],
      );
    });
  });
}
