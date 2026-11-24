import 'package:assay/assay.dart';
import 'package:meta/meta.dart';

/// Whether rules were applied to a file.
enum FileStatus {
  /// The file compiles and the rules that are on judged it.
  judged('judged'),

  /// The file does not compile, or assay could not judge it for a reason
  /// the compile errors name: what is reported of it are its compile
  /// errors, and no rule is applied to it.
  notJudged('not_judged');

  const FileStatus(this.key);

  /// The name of the status in the result schema.
  final String key;
}

/// One file a judgement covers, with its status.
@immutable
final class ResultFile {
  /// Creates the record of the file at [path].
  const ResultFile({
    required this.path,
    required this.status,
    this.changed = false,
  });

  /// The path of the file relative to the project root, with forward slashes.
  final String path;

  /// Whether rules were applied to the file.
  final FileStatus status;

  /// Whether the file is a changed file of the change under judgement. Only
  /// the gate on a change judges a change, so it is `false` everywhere else.
  final bool changed;
}

/// One error-severity diagnostic of a file that does not compile, or the
/// reason assay could not judge a file, see [CompileError.notJudged].
@immutable
final class CompileError {
  /// Creates a compile error.
  const CompileError({
    required this.file,
    required this.range,
    required this.code,
    required this.message,
  });

  /// Creates the record that assay could not judge [file], for the reason
  /// [message] gives, under [code], a code of assay's own. It stands where
  /// the compile errors of a file that does not compile stand, at the
  /// start of the file: such a file is not judged either, and fails a
  /// judgement in the same way.
  const CompileError.notJudged({
    required this.file,
    required this.code,
    required this.message,
  }) : range = const ViolationRange(
         startLine: 1,
         startColumn: 1,
         endLine: 1,
         endColumn: 1,
       );

  /// The code under which assay's engine says that a file is not judged
  /// because what it holds is not valid UTF-8.
  static const fileIsNotUtf8 = 'file_is_not_utf8';

  /// The code under which assay's engine says that a file is not judged
  /// because it cannot be read.
  static const fileCannotBeRead = 'file_cannot_be_read';

  /// The code under which the gate says that a changed Dart file is not
  /// among the files assay's engine judges, although the configuration
  /// does not exclude it.
  static const fileCouldNotBeJudged = 'file_could_not_be_judged';

  /// The code under which assay's engine says that a file is not judged
  /// because a rule threw while it judged the file. A file has one such
  /// reason for each rule that failed on it.
  static const ruleFailed = 'rule_failed';

  /// The code under which the cross-file checks say that a file is not
  /// judged because the pass they share threw while it read the file.
  static const crossFilePassFailed = 'cross_file_pass_failed';

  /// The codes of assay's own, under which it says why it could not judge
  /// a file that may well compile. Every other code is the analyzer's name
  /// of a diagnostic.
  static const Set<String> codesOfAssay = {
    fileIsNotUtf8,
    fileCannotBeRead,
    fileCouldNotBeJudged,
    ruleFailed,
    crossFilePassFailed,
  };

  /// The path of the file relative to the project root, with forward slashes.
  final String file;

  /// Where in [file] the error is.
  final ViolationRange range;

  /// The analyzer's name of the diagnostic, or a code of assay's own for a
  /// file assay could not judge.
  final String code;

  /// The analyzer's message.
  final String message;

  /// Two compile errors are equal when they are alike in every part: the
  /// two engines of the gate report the same compile error alike.
  @override
  bool operator ==(Object other) =>
      other is CompileError &&
      other.file == file &&
      other.range == range &&
      other.code == code &&
      other.message == message;

  @override
  int get hashCode => Object.hash(file, range, code, message);

  @override
  String toString() => '$code at $file:$range: $message';
}
