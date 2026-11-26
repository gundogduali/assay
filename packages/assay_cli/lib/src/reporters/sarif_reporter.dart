import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/printable.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/version.dart';

/// The SARIF reporter: a result as a document of the Static Analysis
/// Results Interchange Format, version 2.1.0, which GitHub shows as code
/// scanning alerts and other tools read as well.
///
/// The document has one run:
///
/// - The tool is assay at its version. Each rule that is violated is one
///   rule descriptor of it, in the order in which the result first names
///   the rule: its name, its tier and what it comes from as properties,
///   the level of its tier as its default, and the address of its
///   documentation page. Only a rule of assay has such a page, so an SDK
///   lint and a cross-file check have no address.
/// - A rule of security, one whose violations carry a security class, has
///   two properties more, after its tier and its source: its `tags`, which
///   are `security`, each weakness of the class as `external/cwe/cwe-295`
///   and its mobile risk as `external/owasp-mobile-2024/m5`, and its
///   `security-severity`, the severity of the class with one decimal as a
///   text, such as `8.1`. GitHub code scanning reads them: it lists the
///   alerts of a rule tagged `security` as security alerts and ranks them
///   by that severity. The level stays that of the rule's tier. Every other
///   descriptor is as it is without them.
/// - Each compile error and each violation is one result of the run, the
///   compile errors first: the rule, the level, the text, the file and the
///   range, which the format ends as the result does, directly after the
///   last character. A compile error and a violation of a blocking rule
///   have the level `error`, a violation of an advisory rule the level
///   `note`. The text of a violation is its message and, on a line below,
///   its how-to-fix text, where it has one.
/// - A result of an asset check is of its file as a whole, an image or
///   another file that is not Dart source and has no line: its region names
///   the first line alone, with no column and no end. The format reads a
///   location without a region as the whole artifact, and GitHub code
///   scanning refuses a result whose location has none.
/// - A violation with related places, a duplicated region with the other
///   copies of its code, has them as the related locations of its result,
///   in the same form as its location, each with an id counted from 1 for
///   each result and the text [relatedText]. GitHub code scanning shows
///   them with the alert; the text of the violation names them as well.
/// - The fingerprint of a violation is one of its partial fingerprints,
///   under [fingerprintKey].
/// - What the baseline says of a violation is its baseline state, in the
///   words of the format: `unchanged` for one the baseline knows and `new`
///   for one it does not. Where the baseline does not apply, the result
///   has no baseline state. Every violation is written, whatever the
///   baseline says of it.
/// - A compile error is a result under its code. It is no rule, so it has
///   no descriptor, and it has no fingerprint.
/// - The one invocation of the run says whether assay could judge: it
///   could not when the configuration is in error, and then each
///   configuration error is a notification on the configuration of the
///   tool. A document for a project on which nothing was judged is
///   therefore not the document of a project without violations.
///
/// A path is written as an address relative to the root of the sources:
/// the path of the result, relative to the project root with forward
/// slashes, with every character an address does not take as its percent
/// code, a backslash and a percent sign of a file name among them. A
/// violation that a suppression hides is left out, and so is what
/// only the gate finds besides: the format has no place for a new
/// suppression, a configuration change or the growth of the baseline. A
/// gate condition is left out as well, one that failed among them: a
/// result of the format is a finding at a place in the code, and a
/// condition measures the project or a change as a whole. The console
/// report, the GitHub reporter and the Markdown reporter name it.
///
/// The document is JSON, and every character of a text that a terminal
/// would act on is an escape of that format in it.
final class SarifReporter implements Reporter {
  /// Creates the reporter.
  const SarifReporter();

  /// The version of the format the reporter writes.
  static const version = '2.1.0';

  /// The address of the published schema of that version.
  static const schema =
      'https://docs.oasis-open.org/sarif/sarif/v2.1.0/errata01/os/schemas/'
      'sarif-schema-2.1.0.json';

  /// The name the reporter gives the tool.
  static const toolName = 'assay';

  /// The name under which the fingerprint of a violation stands among the
  /// partial fingerprints of its result. The number behind the slash is
  /// the version of what the fingerprint is made of.
  static const fingerprintKey = 'assayFingerprint/v1';

  /// The name that stands for the root of the sources, which the paths of
  /// the document are relative to.
  static const sourceRoot = '%SRCROOT%';

  /// The text of a related location: the one kind of related place a
  /// result has is another copy of the code of a duplicated region.
  static const relatedText = 'another copy';

  /// The level of what makes a judgement fail.
  static const _error = 'error';

  static const _encoder = JsonEncoder.withIndent('  ');

  @override
  String report(AssayResult result) {
    // Each violated rule by its name, with its first violation, in the
    // order in which the result first names it.
    final rules = <String, ResultViolation>{};
    for (final violation in result.violations) {
      rules.putIfAbsent(violation.rule, () => violation);
    }
    final document = {
      r'$schema': schema,
      'version': version,
      'runs': [
        {
          'tool': {
            'driver': {
              'name': toolName,
              'version': assayVersion,
              'rules': [
                for (final violation in rules.values) _descriptor(violation),
              ],
            },
          },
          'invocations': [_invocation(result)],
          // A column of a result counts the code units of a Dart string.
          'columnKind': 'utf16CodeUnits',
          'results': _resultsOf(result, {
            for (final (place, rule) in rules.keys.indexed) rule: place,
          }),
        },
      ],
    };
    return '${jsonWithEscapes(_encoder.convert(document))}\n';
  }

  /// The results of the run that made [result]: its compile errors, and its
  /// violations, each with the place of its rule among the rule
  /// descriptors, which [placeOf] gives by the name of the rule.
  static List<Map<String, Object?>> _resultsOf(
    AssayResult result,
    Map<String, int> placeOf,
  ) => [
    for (final error in result.compileErrors)
      {
        'ruleId': error.code,
        'level': _error,
        'message': {'text': error.message},
        'locations': [_location(error.file, error.range)],
      },
    for (final violation in result.violations)
      {
        'ruleId': violation.rule,
        'ruleIndex': placeOf[violation.rule],
        'level': _levelOf(violation.tier),
        'message': {'text': violation.messageWithHowToFix},
        'locations': [
          _location(
            violation.file,
            violation.isOfWholeFile ? null : violation.range,
          ),
        ],
        if (violation.relatedPlaces.isNotEmpty)
          'relatedLocations': _relatedLocationsOf(violation),
        'partialFingerprints': {
          fingerprintKey: violation.fingerprint.published,
        },
        if (result.baselineStateOf(violation) case final state?)
          'baselineState': _baselineStateOf(state),
      },
  ];

  /// The related locations of [violation], one for each of its related
  /// places, in their order and with their ids counted from 1.
  static List<Map<String, Object?>> _relatedLocationsOf(
    ResultViolation violation,
  ) => [
    for (final (index, place) in violation.relatedPlaces.indexed)
      {
        'id': index + 1,
        ..._location(place.file, place.range),
        'message': {'text': relatedText},
      },
  ];

  /// The level that stands for [tier]. This is the one place that maps the
  /// tiers to the levels of the format.
  static String _levelOf(Tier tier) => switch (tier) {
    Tier.blocking => _error,
    Tier.advisory => 'note',
  };

  /// The baseline state of the format that stands for [state].
  static String _baselineStateOf(BaselineState state) => switch (state) {
    BaselineState.known => 'unchanged',
    BaselineState.notKnown => 'new',
  };

  /// The rule descriptor of the rule of [violation], the first violation
  /// of that rule in a result: each violation of a rule carries the tier,
  /// the source and the security class of the rule.
  static Map<String, Object?> _descriptor(ResultViolation violation) => {
    'id': violation.rule,
    if (violation.source == ViolationSource.assay)
      'helpUri': '${ruleDocumentationAddress(violation.rule)}',
    'defaultConfiguration': {'level': _levelOf(violation.tier)},
    'properties': {
      'tier': switch (violation.tier) {
        Tier.blocking => 'blocking',
        Tier.advisory => 'advisory',
      },
      'source': violation.source.key,
      if (violation.security case final security?) ...{
        'tags': security.tags,
        'security-severity': security.severity.toStringAsFixed(1),
      },
    },
  };

  /// The invocation of the run that made [result]: whether assay could
  /// judge, and the configuration errors that kept it from judging.
  static Map<String, Object?> _invocation(AssayResult result) {
    final errors = result.configuration.errors;
    return {
      'executionSuccessful': errors.isEmpty,
      if (errors.isNotEmpty)
        'toolConfigurationNotifications': [
          for (final error in errors)
            {
              'level': _error,
              'message': {
                'text': [error.file, ?error.key, error.message].join(': '),
              },
            },
        ],
    };
  }

  /// The place of [range] in [file], a path as a result names it, or the
  /// whole of [file] without a range: a region of its first line, which is
  /// the least of a region that code scanning takes.
  static Map<String, Object?> _location(String file, ViolationRange? range) => {
    'physicalLocation': {
      'artifactLocation': {
        // Segment by segment: taken as one path, a backslash would be read
        // as a separator and a percent sign as the start of a code.
        'uri': '${Uri(pathSegments: file.split('/'))}',
        'uriBaseId': sourceRoot,
      },
      'region': range == null
          ? {'startLine': 1}
          : {
              'startLine': range.startLine,
              'startColumn': range.startColumn,
              'endLine': range.endLine,
              'endColumn': range.endColumn,
            },
    },
  };
}
