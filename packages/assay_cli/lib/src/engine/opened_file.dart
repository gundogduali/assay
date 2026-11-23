import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result_file.dart';

/// A Dart file of a project as assay's engine opens it: resolved, or not
/// judged, with why not.
typedef OpenedFile = ({ResolvedUnit? unit, List<CompileError> whyNot});

/// The absolute paths of the files of [project] that a command is asked
/// for under [configuration], in the order of their relative paths: every
/// one of the project's judged files when [paths] is empty, and else those
/// at and below the absolute [paths].
List<String> filesAskedFor(
  Project project,
  Configuration configuration, {
  required List<String> paths,
}) {
  final context = project.pathContext;
  bool isAsked(String file) =>
      paths.isEmpty ||
      paths.any((path) => path == file || context.isWithin(path, file));
  return [
    for (final path in project.judgedFiles(configuration))
      if (isAsked(path)) path,
  ];
}

/// The absolute path of [path], a path a command was given in [project],
/// as [filesAskedFor] takes it. A path outside the project, and a path at
/// which there is no file or directory, end the command through
/// [usageError] with what is wrong.
String pathAskedFor(
  Project project,
  String path, {
  required Never Function(String message) usageError,
}) {
  final absolute = project.absolutePath(path);
  if (!project.contains(absolute)) {
    usageError('The path `$path` is outside the project.');
  }
  if (!project.exists(absolute)) {
    usageError('There is no file or directory at `$path`.');
  }
  return absolute;
}

/// Opens the Dart file of [project] at the absolute [path], which a result
/// names [file]: its resolved compilation unit, or why it is not judged.
///
/// A file that does not compile is not judged, and its compile errors say
/// why. No suppression changes that: a compile error counts also where a
/// suppression names it. Neither is a file judged that cannot be read, or
/// that is not valid UTF-8: the analyzer would read it as empty, and why it
/// is not judged stands where its compile errors would.
Future<OpenedFile> openFile(
  Project project,
  String path, {
  required String file,
}) async {
  final (:resolved, :whyNot) = await readFile(project, path, file: file);
  if (resolved == null || whyNot.isNotEmpty) {
    return (unit: null, whyNot: whyNot);
  }
  return (unit: ResolvedUnit.of(resolved), whyNot: const <CompileError>[]);
}

/// Reads the Dart file of [project] at the absolute [path], which a result
/// names [file], as [openFile] opens it, and keeps what the analyzer made
/// of it also where it is not judged: the file as the analyzer resolves
/// it, with why it is not judged. That is empty for a file that is
/// judged. What is resolved is `null` only for a file that cannot be read,
/// or that is not valid UTF-8; for a file that does not compile it is
/// what the analyzer could make of it, which its compile errors are in.
Future<({ResolvedUnitResult? resolved, List<CompileError> whyNot})> readFile(
  Project project,
  String path, {
  required String file,
}) async {
  if (project.whyNotRead(path, file: file) case final why?) {
    return (resolved: null, whyNot: [why]);
  }
  final resolved = await _resolved(project, path);
  return (resolved: resolved, whyNot: _compileErrorsOf(resolved, file));
}

/// The file at [path] as the analyzer resolves it.
///
/// The analyzer hands out no compile error that a suppression of the file
/// names. A file with a suppression is therefore asked for its compile
/// errors without its suppressions first; that answer holds them all.
Future<ResolvedUnitResult> _resolved(Project project, String path) async {
  final unsuppressed = await project.resolveWithoutSuppressions(path);
  return unsuppressed == null || !_hasCompileError(unsuppressed)
      ? await project.resolve(path)
      : unsuppressed;
}

bool _hasCompileError(ResolvedUnitResult resolved) => resolved.diagnostics.any(
  (diagnostic) => diagnostic.severity == Severity.error,
);

/// The error-severity diagnostics of [resolved], the file a result names
/// [file], in source order.
List<CompileError> _compileErrorsOf(ResolvedUnitResult resolved, String file) {
  final errors =
      resolved.diagnostics
          .where((diagnostic) => diagnostic.severity == Severity.error)
          .toList()
        ..sort((a, b) => a.offset.compareTo(b.offset));
  return [
    for (final error in errors)
      CompileError(
        file: file,
        range: _rangeOf(resolved, error.offset, error.length),
        code: error.diagnosticCode.lowerCaseName,
        message: error.message,
      ),
  ];
}

ViolationRange _rangeOf(ResolvedUnitResult resolved, int offset, int length) {
  final start = resolved.lineInfo.getLocation(offset);
  final end = resolved.lineInfo.getLocation(offset + length);
  return ViolationRange(
    startLine: start.lineNumber,
    startColumn: start.columnNumber,
    endLine: end.lineNumber,
    endColumn: end.columnNumber,
  );
}
