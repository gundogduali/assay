import 'dart:convert';

import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// The version of the report of the standard analysis command that is read.
const _reportVersion = 1;

/// The diagnostics of [reports] that the gate judges, in the order of
/// their files and in source order in each: without those under the name
/// of a rule of assay, and each of the rest once. Each of [reports] is
/// the one line of the report of one run of the command for [project],
/// and [rules] holds the rules of assay.
///
/// Throws a [CommandFailed] when a report cannot be read.
List<Diagnostic> judgedDiagnostics(
  List<String> reports,
  Project project,
  RuleRegistry rules,
) {
  final List<Diagnostic> read;
  try {
    read = [for (final report in reports) ..._read(report, project)];
  } on FormatException catch (exception) {
    throw CommandFailed.unreadable(exception);
  }
  final ofAssay = {for (final rule in rules.rules) rule.name};
  // The two copies of a diagnostic that the command wrote twice are alike
  // in every part.
  final seen = <Object>{};
  return read
      .where((diagnostic) => !ofAssay.contains(diagnostic.code))
      .where((diagnostic) => seen.add(diagnostic.parts))
      .toList()
    ..sort(Diagnostic.compare);
}

/// The diagnostics of [report], the one line of the command's report for
/// [project].
///
/// Throws a [FormatException] when the line is not a report of the
/// version read here.
List<Diagnostic> _read(String report, Project project) {
  final Object? content = jsonDecode(report);
  final roots = {project.root, project.rootBehindLinks};
  return switch (content) {
    {'version': _reportVersion, 'diagnostics': final List<Object?> entries} => [
      for (final entry in entries) Diagnostic.read(entry, project, roots),
    ],
    {'version': final Object version} when version != _reportVersion =>
      throw FormatException(
        'it is of version $version, and assay reads version '
        '$_reportVersion',
      ),
    _ => throw const FormatException('it has no list of diagnostics'),
  };
}

/// The compile errors among [diagnostics]: those of error severity.
List<CompileError> compileErrorsAmong(List<Diagnostic> diagnostics) => [
  for (final diagnostic in diagnostics)
    if (diagnostic.tier == null)
      CompileError(
        file: diagnostic.file,
        range: diagnostic.range,
        code: diagnostic.code,
        message: diagnostic.message,
      ),
];

/// The violations among [diagnostics], which are in source order, each
/// with its fingerprint: built as for a rule of assay, with the code of
/// the diagnostic as the rule name.
List<ResultViolation> violationsAmong(
  List<Diagnostic> diagnostics,
  Project project,
) {
  final violations = [
    for (final diagnostic in diagnostics)
      if (diagnostic.tier case final tier?) (diagnostic, tier),
  ];
  final texts = <String, ({String content, LineInfo lineInfo})>{};
  String lineOf(Diagnostic diagnostic) {
    final text = texts.putIfAbsent(diagnostic.path, () {
      final content = project.textOf(diagnostic.path);
      return (content: content, lineInfo: LineInfo.fromContent(content));
    });
    return lineAt(text.content, text.lineInfo, diagnostic.range.startLine);
  }

  final fingerprints = fingerprintsOf([
    for (final (diagnostic, _) in violations)
      (rule: diagnostic.code, file: diagnostic.file, line: lineOf(diagnostic)),
  ]);
  return [
    for (final (index, (diagnostic, tier)) in violations.indexed)
      ResultViolation(
        rule: diagnostic.code,
        source: ViolationSource.sdk,
        tier: tier,
        file: diagnostic.file,
        range: diagnostic.range,
        message: diagnostic.message,
        howToFix: diagnostic.correction ?? '',
        fingerprint: fingerprints[index],
      ),
  ];
}

/// The command did not run, or its report cannot be read.
final class CommandFailed implements Exception {
  /// Creates the failure that [reason] describes, a sentence without its
  /// full stop.
  CommandFailed(String reason) : reason = '$reason.';

  /// The failure of a report that could not be read, as [exception] says.
  CommandFailed.unreadable(FormatException exception)
    : this(
        'The standard analysis command wrote a report that could not be '
        'read: ${firstLineOf(exception.message)}',
      );

  /// What went wrong, as a sentence.
  final String reason;

  @override
  String toString() => reason;
}

/// One diagnostic of the report of the standard analysis command.
final class Diagnostic {
  Diagnostic._({
    required this.code,
    required this.tier,
    required this.path,
    required this.file,
    required this.range,
    required this.message,
    required this.correction,
  });

  /// Reads [entry], one diagnostic of the report for [project], whose root
  /// the report names by one of [roots].
  ///
  /// Throws a [FormatException] when [entry] is not a diagnostic as the
  /// report of the version read here states one.
  factory Diagnostic.read(Object? entry, Project project, Set<String> roots) {
    if (entry case {
      'code': final String code,
      'severity': final String severity,
      'location': {
        'file': final String path,
        'range': {
          'start': {'line': final int startLine, 'column': final int start},
          'end': {'line': final int endLine, 'column': final int end},
        },
      },
      'problemMessage': final String message,
    }) {
      return Diagnostic._(
        code: code,
        tier: _tierOf(severity, code),
        path: path,
        file: _fileOf(path, project, roots),
        range: ViolationRange(
          startLine: startLine,
          startColumn: start,
          endLine: endLine,
          endColumn: end,
        ),
        message: message,
        correction: switch (entry['correctionMessage']) {
          final String correction => correction,
          _ => null,
        },
      );
    }
    throw const FormatException('a diagnostic lacks a part');
  }

  /// The tier that [severity] stands for, the severity of the diagnostic
  /// `code`, or `null` for an error.
  static Tier? _tierOf(String severity, String code) => switch (severity) {
    'ERROR' => null,
    'WARNING' => Tier.blocking,
    'INFO' => Tier.advisory,
    _ => throw FormatException(
      'the diagnostic `$code` has the severity $severity',
    ),
  };

  /// The file at the absolute path [path] as a result of [project] names
  /// it. The report names the root of the project by one of [roots].
  static String _fileOf(String path, Project project, Set<String> roots) {
    final context = project.pathContext;
    final root = roots.firstWhere(
      (root) => context.isWithin(root, path),
      orElse: () => project.root,
    );
    return project.relativePath(
      context.join(project.root, context.relative(path, from: root)),
    );
  }

  /// The code of the diagnostic: the name of an SDK lint, of a diagnostic
  /// of the analyzer's own, or of a rule of a plugin.
  final String code;

  /// The tier the severity stands for, or `null` for an error.
  final Tier? tier;

  /// The absolute path of the file, as the report gives it.
  final String path;

  /// The file as a result names it: relative to the project root, with
  /// forward slashes.
  final String file;

  /// Where the diagnostic is.
  final ViolationRange range;

  /// What the diagnostic says.
  final String message;

  /// The command's correction text, or `null` when it gave none.
  final String? correction;

  /// Every part of the diagnostic: two diagnostics with equal parts are one
  /// that the command wrote twice.
  Object get parts => (code, tier, path, range, message, correction);

  /// The order of the files, source order in a file, and the code where two
  /// diagnostics start together.
  static int compare(Diagnostic a, Diagnostic b) {
    final byFile = a.file.compareTo(b.file);
    if (byFile != 0) return byFile;
    final byLine = a.range.startLine.compareTo(b.range.startLine);
    if (byLine != 0) return byLine;
    final byColumn = a.range.startColumn.compareTo(b.range.startColumn);
    return byColumn != 0 ? byColumn : a.code.compareTo(b.code);
  }
}
