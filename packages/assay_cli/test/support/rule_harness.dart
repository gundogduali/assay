/// assay's own rule-test harness: source text and rule parameters in,
/// violations out, through assay's engine.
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

/// The violations of [rule] in [source], as assay's engine reports them.
///
/// [parameters] are the rule parameters of the test, by name; a rule parameter
/// that is not named has its default. [path] is where the source is placed in
/// the harness's in-memory project, relative to its root; it is the file a
/// violation carries. No path is excluded.
///
/// [usesFlutter] says whether the in-memory project uses Flutter, and so has
/// the stand-in packages among its packages. Unless it is given, the project
/// of a rule of Flutter scope uses Flutter and the project of any other rule
/// does not.
///
/// Throws an [ArgumentError] when [parameters] names a rule parameter the
/// rule does not have, or gives one a value of the wrong type. Throws
/// [SourceDoesNotCompile] when [source] has a compile error, because a file
/// that does not compile is not judged.
Future<List<ResultViolation>> violationsOf(
  Rule rule,
  String source, {
  Map<String, Object?> parameters = const {},
  String path = 'lib/source.dart',
  bool? usesFlutter,
}) async {
  final rules = RuleRegistry([rule]);
  // JSON is YAML, so the rule parameters are written as they are.
  final project = memoryProject(
    {
      'analysis_options.yaml':
          '''
$adoptsPreset
assay:
  exclude: []
  rules:
    ${rule.name}: ${jsonEncode(parameters)}
''',
      path: source,
    },
    rulesOn: [rule.name],
    usesFlutter: usesFlutter ?? rule.scope == RuleScope.flutter,
  );
  try {
    final configuration = project.readConfiguration(rules);
    if (configuration.hasErrors) {
      throw ArgumentError.value(
        parameters,
        'parameters',
        configuration.errors.map((error) => error.message).join(' '),
      );
    }
    final result = await Engine(rules: rules).judge(project, configuration);
    if (result.compileErrors.isNotEmpty) {
      throw SourceDoesNotCompile([
        for (final error in result.compileErrors)
          '${error.file}:${error.range.startLine}:'
              '${error.range.startColumn}: ${error.message}',
      ]);
    }
    return result.violations;
  } finally {
    await project.dispose();
  }
}

/// Matches a violation of the rule named [rule] that covers exactly the given
/// range. Lines and columns are one-based; the end is the position directly
/// after the last character.
Matcher isViolationOf(
  String rule, {
  required int startLine,
  required int startColumn,
  required int endLine,
  required int endColumn,
}) {
  final range = ViolationRange(
    startLine: startLine,
    startColumn: startColumn,
    endLine: endLine,
    endColumn: endColumn,
  );
  return isA<ResultViolation>()
      .having((violation) => violation.rule, 'rule', rule)
      .having((violation) => violation.range, 'range', range);
}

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
