/// What the reporters make of a result whose every text carries characters
/// a terminal would act on: an escape sequence that clears the screen, one
/// that sets the title, a bell, a line feed, a carriage return, an escape
/// code of the console style's own, a control sequence introducer of the
/// second set and a character that turns the direction of the text.
library;

import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/comparisons.dart';
import '../support/gate_inputs.dart';
import '../support/markdown_tables.dart';
import '../support/results.dart';
import '../support/snapshots.dart';
import '../support/violations.dart';

const _hostile = 'a\x1B[2J\x1B]0;owned\x07\nb\x1B[31m\x9B31m\u202Ec\rd';

/// [_hostile] in the form in which it is seen. It stands in the place of
/// [_hostile] in the result that is compared with: a text of one line, as
/// long, with nothing to act on.
const _seen = r'a\x1B[2J\x1B]0;owned\x07\nb\x1B[31m\x9B31m\u202Ec\rd';

final RegExp _acting = RegExp(
  r'[\x00-\x09\x0B-\x1F\x7F-\x9F\u2028\u2029\u202A-\u202E\u2066-\u2069]',
);

/// A result of the gate on a change with [text] in every text of it that
/// comes from what a project holds, compared with a snapshot with [text]
/// in its branch, its preset and its versions.
AssayResult _gateResult(String text) => comparedWith(
  _judgedChange(text),
  latestPointOf([
    gateRecord('3f1c2ab', 20, {
      'commit': {'branch': 'main$text'},
      'versions': {'assay': '0.1.0$text'},
      'configuration': {'preset': 'strict$text'},
    }),
  ]),
);

/// The judgement of a change with [text] in every text of it that comes
/// from what a project holds.
AssayResult _judgedChange(String text) {
  final known = violationIn('lib/$text.dart', line: 3);
  return decideGate(
    InputParts(
      files: [judged('lib/$text.dart'), notJudged('lib/broken$text.dart')],
      changedFiles: ['lib/$text.dart', 'lib/broken$text.dart'],
      compileErrors: [
        compileErrorIn(
          'lib/broken$text.dart',
          code: 'code_$text',
          message: 'It does not compile: $text.',
        ),
      ],
      violations: [
        known,
        violationIn(
          'lib/$text.dart',
          of: Reported(
            rule: 'rule_$text',
            message: 'The message says $text.',
            howToFix: 'Fix $text.',
          ),
        ),
        advisoryIn(
          'lib/$text.dart',
          of: Reported.advisory(message: 'Long: $text.', howToFix: text),
        ),
      ],
      baseline: GateBaseline(
        known: [known.fingerprint],
        growth: [
          BaselineGrowthEntry(
            fingerprint: Fingerprint(
              rule: 'rule_$text',
              file: 'lib/grown$text.dart',
              lineDigest: 'd0',
              ordinal: 0,
            ),
            addedIn: 2,
          ),
        ],
      ),
      newSuppressions: [
        newSuppressionIn('lib/$text.dart', code: 'assay/$text'),
      ],
      newCoverageIgnores: [newCoverageIgnoreIn('lib/$text.dart')],
      configurationChanges: [
        ConfigurationChange(
          key: 'assay.rules.$text.enabled',
          before: text,
          after: [text],
        ),
      ],
      wholeProject: WholeProjectResults(
        violations: [
          crossFileIn(
            'lib/untouched$text.dart',
            of: Reported.crossFile(message: 'Unused: $text.'),
          ),
          duplicatedIn(
            'lib/copied$text.dart',
            copies: [placeIn('lib/copy$text.dart')],
          ),
        ],
        compileErrors: [compileErrorIn('lib/elsewhere$text.dart')],
      ),
    ).input,
  ).result;
}

/// A result of `check` under a configuration in error, with [text] in
/// every text of it.
AssayResult _checkResult(String text) => ResultParts(
  preset: 'core$text',
  rulesOff: ['off_$text'],
  configurationErrors: [
    ResultConfigurationError(
      file: 'options/$text.yaml',
      key: 'assay.rules.$text',
      message: 'assay has no rule named `$text`.',
    ),
  ],
  files: [judged('lib/$text.dart')],
  violations: [violationIn('lib/$text.dart', of: Reported(rule: 'rule_$text'))],
).result;

/// The two results with [text] in them.
List<AssayResult> _results(String text) => [
  _gateResult(text),
  _checkResult(text),
];

int _lines(String text) => const LineSplitter().convert(text).length;

void main() {
  group('a result whose texts carry characters a terminal acts on', () {
    final reporters = <String, Reporter>{
      'the console reporter in the plain form': const ConsoleReporter(),
      'the console reporter in the form for a terminal': const ConsoleReporter(
        style: ConsoleStyle.terminal,
      ),
      'the full report of the gate': const ConsoleReporter.fullReport(),
      'the GitHub reporter': const GithubReporter(),
      'the Markdown reporter': const MarkdownReporter(),
      'the JSON reporter': const JsonReporter(),
      'the SARIF reporter': const SarifReporter(),
      'the GitLab reporter': const GitlabReporter(),
    };

    for (final MapEntry(key: name, value: reporter) in reporters.entries) {
      test('is written by $name with none of them but the line feeds of '
          'its own lines and the escape codes of its own colours, of '
          'which there are as many as for a result without them', () {
        for (final (index, hostile) in _results(_hostile).indexed) {
          final written = reporter.report(hostile);
          final plain = reporter.report(_results(_seen)[index]);

          expect(
            _acting.allMatches(written.replaceAll(ConsoleStyle.ownCodes, '')),
            isEmpty,
            reason: written,
          );
          expect(_lines(written), _lines(plain), reason: written);
          expect(
            ConsoleStyle.ownCodes.allMatches(written).length,
            ConsoleStyle.ownCodes.allMatches(plain).length,
          );
        }
      });
    }

    test('is shown by the console reporter in a form that is seen, in the '
        'heading of a file, in a row and in a message', () {
      final written = const ConsoleReporter().report(_gateResult(_hostile));
      expect(written, contains('| lib/$_seen.dart  '));
      expect(written, contains(' rule_$_seen  blocking'));
      expect(written, contains('The message says $_seen. '));
      expect(written, contains(' code_$_seen '));
    });

    test('is shown by the Markdown reporter in a form that is seen, in the '
        'heading and in an event of the comparison with a snapshot', () {
      final lines = const MarkdownReporter()
          .report(_gateResult(_hostile))
          .split('\n');
      final heading = lines.firstWhere((line) => line.startsWith('### Since'));
      final preset = lines.firstWhere(
        (line) => line.startsWith('- The preset changed'),
      );

      expect(
        shownText(heading.substring('### Since '.length)),
        'main$_seen (3f1c2ab, 2026-11-20)',
      );
      expect(
        shownText(preset.substring('- '.length)),
        'The preset changed: strict$_seen → core.',
      );
    });

    test('says the same to what reads the JSON of the three reporters '
        'that write JSON: each character is an escape of the format', () {
      final result = _gateResult(_hostile);
      const message = 'The message says $_hostile.';

      final own = jsonDecode(const JsonReporter().report(result));
      final sarif = jsonDecode(const SarifReporter().report(result));
      final gitlab = jsonDecode(const GitlabReporter().report(result));

      expect(jsonEncode(own), contains(jsonEncode(message)));
      expect(
        jsonEncode(sarif),
        contains(jsonEncode('$message\nFix $_hostile.')),
      );
      expect(jsonEncode(gitlab), contains(jsonEncode(message)));
    });

    test('names the path of a related place, in the JSON reporter with each '
        'character as an escape of the format and in the SARIF reporter in '
        'an address, which has none of them', () {
      final result = _gateResult(_hostile);
      const copy = 'lib/copy$_hostile.dart';

      final own = const JsonReporter().report(result);
      final sarif = const SarifReporter().report(result);

      expect(jsonEncode(jsonDecode(own)), contains(jsonEncode(copy)));
      expect(own, contains(r'"file": "lib/copya\u001b[2J'));
      expect(sarif, contains('"uri": "${Uri(pathSegments: copy.split('/'))}"'));
    });

    test('is written by the GitHub reporter with the line feed between a '
        'message and its how-to-fix text as the escape of the format, '
        'and every other such character in a form that is seen', () {
      final written = const GithubReporter().report(_gateResult(_hostile));
      final seen = _seen.replaceFirst(r'\n', '%0A');

      expect(written, contains('::The message says $seen.%0AFix $seen.\n'));
    });
  });
}
