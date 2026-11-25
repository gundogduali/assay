/// assay's own rule-test harness: source text and rule parameters in,
/// violations out, through assay's engine; and for a rule with a fix,
/// source text in and fixed source text out, as `assay fix` fixes it.
///
/// The source lives in memory only. It is resolved for real by the analyzer
/// library, against the Dart SDK that runs the test, and judged by the engine
/// under a configuration that switches on the rule under test alone: the
/// in-memory project adopts a preset that holds that one rule. A rule
/// is therefore tested here as `check` runs it: with its rule parameters read
/// from the `assay:` key, and with suppressions applied.
library;

import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import 'memory_project.dart';

/// Where the harness places the source of a test: at which path of its
/// in-memory project, and whether that project uses Flutter.
final class Placed {
  /// Creates the place at [path] of a project that uses Flutter as
  /// [usesFlutter] says and holds the files [beside] the source.
  const Placed({
    this.path = 'lib/source.dart',
    this.usesFlutter,
    this.beside = const {},
  });

  /// Where the source is placed in the harness's in-memory project,
  /// relative to its root; it is the file a violation carries.
  final String path;

  /// Whether the in-memory project uses Flutter, and so has the stand-in
  /// packages among its packages. When it is `null`, the project of a rule
  /// of Flutter scope uses Flutter and the project of any other rule does
  /// not.
  final bool? usesFlutter;

  /// The other files of the in-memory project: the text of each by its
  /// path relative to the project root, with forward slashes. They are
  /// judged like the source.
  final Map<String, String> beside;
}

/// The violations of [rule] in [source], as assay's engine reports them
/// where no standard analysis of an SDK runs beside it: the rule leaves no
/// place to a diagnostic of the SDK, whatever SDK runs the test.
///
/// [parameters] are the rule parameters of the test, by name; a rule parameter
/// that is not named has its default. [placed] is where the source is placed:
/// at `lib/source.dart` unless given. No path is excluded.
///
/// Throws an [ArgumentError] when [parameters] names a rule parameter the
/// rule does not have, or gives one a value of the wrong type. Throws
/// [SourceDoesNotCompile] when [source] has a compile error, because a file
/// that does not compile is not judged.
Future<List<ResultViolation>> violationsOf(
  Rule rule,
  String source, {
  Map<String, Object?> parameters = const {},
  Placed placed = const Placed(),
}) async {
  final rules = RuleRegistry([rule]);
  final project = _projectOf(
    rule,
    source,
    _optionsOf(rule, parameters: parameters),
    placed,
  );
  try {
    final configuration = _configurationOf(project, rules, parameters);
    final result = await Engine(
      rules: rules,
      sdk: null,
    ).judge(project, configuration);
    _refuseCompileErrors(result);
    return result.violations;
  } finally {
    await project.dispose();
  }
}

/// The violations of [rule] in [source] that assay's engine reports beside
/// the standard analysis of an SDK that reports the diagnostic the rule
/// names by its `reportedBySdk`: on the first release of the SDK that
/// reports it, with the diagnostic switched on in the options where it is
/// an SDK lint. They are the violations of the forms that the diagnostic
/// leaves out; the rule leaves the others to it.
///
/// [placed] is as for [violationsOf]. Throws an [ArgumentError] for a rule
/// that names no diagnostic of the SDK, and [SourceDoesNotCompile] as
/// [violationsOf] does.
Future<List<ResultViolation>> violationsBesideSdk(
  Rule rule,
  String source, {
  Placed placed = const Placed(),
}) async {
  final diagnostic =
      rule.reportedBySdk ??
      (throw ArgumentError.value(
        rule.name,
        'rule',
        'The rule names no diagnostic of the SDK',
      ));
  final rules = RuleRegistry([rule]);
  final project = _projectOf(
    rule,
    source,
    _optionsOf(rule, sdkLint: diagnostic.isLint ? diagnostic.code : null),
    placed,
  );
  try {
    final configuration = _configurationOf(project, rules, const {});
    final result = await Engine(
      rules: rules,
      sdk: diagnostic.since,
    ).judge(project, configuration);
    _refuseCompileErrors(result);
    return result.violations;
  } finally {
    await project.dispose();
  }
}

/// The in-memory project of a test of [rule] on [source], placed as
/// [placed] says, with [options] as its root options file.
Project _projectOf(Rule rule, String source, String options, Placed placed) =>
    memoryProject(
      {'analysis_options.yaml': options, ...placed.beside, placed.path: source},
      rulesOn: [rule.name],
      usesFlutter: placed.usesFlutter ?? rule.scope == RuleScope.flutter,
    );

/// The root options file of a test of [rule] under the rule parameters
/// [parameters], with the SDK lint [sdkLint] switched on where it is given.
String _optionsOf(
  Rule rule, {
  Map<String, Object?> parameters = const {},
  String? sdkLint,
}) =>
    // JSON is YAML, so the rule parameters are written as they are.
    '''
$adoptsPreset
assay:
  exclude: []
  rules:
    ${rule.name}: ${jsonEncode(parameters)}
${sdkLint == null ? '' : 'linter:\n  rules:\n    - $sdkLint\n'}''';

/// The configuration of [project], checked against [rules]. Throws an
/// [ArgumentError] when it is in error, which is when [parameters] are
/// wrong for the rule.
Configuration _configurationOf(
  Project project,
  RuleRegistry rules,
  Map<String, Object?> parameters,
) {
  final configuration = project.readConfiguration(rules);
  if (configuration.hasErrors) {
    throw ArgumentError.value(
      parameters,
      'parameters',
      configuration.errors.map((error) => error.message).join(' '),
    );
  }
  return configuration;
}

/// Throws [SourceDoesNotCompile] when [result] holds a compile error.
void _refuseCompileErrors(AssayResult result) {
  if (result.compileErrors.isEmpty) return;
  throw SourceDoesNotCompile([
    for (final error in result.compileErrors)
      '${error.file}:${error.range.startLine}:'
          '${error.range.startColumn}: ${error.message}',
  ]);
}

/// [source] as `assay fix` leaves it with the fix of [rule] applied at
/// every violation of the rule, in one pass, as assay's engine judges it
/// where no standard analysis of an SDK runs beside it.
///
/// [parameters] and [placed] are as for [violationsOf]. A fix that is left
/// for the next run because it overlaps another one is not applied, as in
/// one run of `assay fix`. Throws [SourceDoesNotCompile] when [source] has a
/// compile error, because a file that does not compile is not judged and
/// not fixed.
Future<String> fixedSource(
  Rule rule,
  String source, {
  Map<String, Object?> parameters = const {},
  Placed placed = const Placed(),
}) async {
  final rules = RuleRegistry([rule]);
  final project = _projectOf(
    rule,
    source,
    _optionsOf(rule, parameters: parameters),
    placed,
  );
  try {
    final configuration = _configurationOf(project, rules, parameters);
    final plan = await Fixer(
      rules: rules,
      sdk: null,
    ).plan(project, configuration);
    _refuseCompileErrors(plan.judged);
    final path = project.absolutePath(placed.path);
    for (final file in plan.files) {
      if (file.path == path) return file.after;
    }
    return source;
  } finally {
    await project.dispose();
  }
}

/// Matches a violation of the rule named [rule] that covers exactly
/// [range]. Lines and columns are one-based; the end is the position
/// directly after the last character.
Matcher isViolationOf(String rule, ViolationRange range) =>
    isA<ResultViolation>()
        .having((violation) => violation.rule, 'rule', rule)
        .having((violation) => violation.range, 'range', range);

/// Thrown by [violationsOf] when the source of a test does not compile.
final class SourceDoesNotCompile implements Exception {
  /// Creates the error for the compile errors [errors].
  SourceDoesNotCompile(this.errors);

  /// The compile errors, one line each.
  final List<String> errors;

  @override
  String toString() =>
      'The source of the test does not compile:\n${errors.join('\n')}';
}
