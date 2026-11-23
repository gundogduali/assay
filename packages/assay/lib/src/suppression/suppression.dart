import 'package:meta/meta.dart';

/// How much of a file a suppression silences.
enum SuppressionScope {
  /// One location: a single line of the file.
  line,

  /// The whole file.
  file,
}

/// An in-source comment that silences rules or SDK lints at one location or
/// for one file.
///
/// It is the analyzer's own comment form, read as the analyzer reads it.
@immutable
final class Suppression {
  /// Creates a suppression.
  const Suppression({
    required this.line,
    required this.column,
    required this.scope,
    required this.appliesToLine,
    required this.codes,
    required this.isJustified,
  });

  /// The one-based line the comment starts on.
  final int line;

  /// The one-based column the comment starts at.
  final int column;

  /// Whether the suppression is for one location or for the whole file.
  final SuppressionScope scope;

  /// The one-based line a suppression for one location silences: the line of
  /// the comment when code stands before it, the next line when the comment
  /// has a line of its own. `null` for a suppression for the whole file.
  final int? appliesToLine;

  /// The codes the suppression names, in the order written.
  ///
  /// A code is a name in lower case, such as `unused_import`, which names an
  /// SDK lint, an analyzer diagnostic or a rule of assay; a plugin's rule
  /// with the plugin prefix as written, such as `assay/avoid_dynamic`; or a
  /// blanket form that names a whole class of diagnostics, such as
  /// `type=lint`.
  final List<String> codes;

  /// Whether the suppression has a justification: a plain comment on the line
  /// directly above it.
  final bool isJustified;

  /// The prefix a suppression may name a rule of assay with: the name of
  /// assay's analyzer plugin.
  static const pluginPrefix = 'assay';

  /// Whether the suppression names [code] and covers the one-based [line].
  bool silences(String code, {required int line}) =>
      codes.contains(code) &&
      (scope == SuppressionScope.file || appliesToLine == line);

  /// Whether the suppression names the rule of assay [rule] and covers the
  /// one-based [line].
  ///
  /// It names the rule in either of two forms: with [pluginPrefix], as
  /// `assay/avoid_dynamic`, or by the name alone, as `avoid_dynamic`, the
  /// way a suppression names an SDK lint. The name alone means the rule of
  /// assay because [rule] is the name of a rule of the rule registry, and no
  /// such name is the name of an SDK lint or of an analyzer diagnostic. A
  /// blanket form is not a name of the rule: what it silences, each host
  /// decides.
  bool silencesRule(String rule, {required int line}) =>
      silences('$pluginPrefix/$rule', line: line) || silences(rule, line: line);

  @override
  String toString() =>
      '${scope.name} suppression of ${codes.join(', ')} at $line:$column';
}
