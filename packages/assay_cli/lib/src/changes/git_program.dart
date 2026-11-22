import 'package:meta/meta.dart';

/// How assay runs git.
@immutable
final class GitProgram {
  /// Creates the way to run git: the program [executable], which is the
  /// `git` of the search path unless given, in [environment], which is the
  /// environment of assay's own process unless given.
  const GitProgram({this.executable = 'git', this.environment});

  /// The program that is run.
  final String executable;

  /// The environment git runs in, or `null` for the environment of assay's
  /// own process.
  final Map<String, String>? environment;
}

/// Git did not answer a question about the changed files. It is never
/// taken for an answer: no changed files would be a judgement of nothing.
@immutable
final class GitFailure implements Exception {
  /// Creates the failure that [message] describes.
  const GitFailure(this.message);

  /// What git was asked, where, and what it said.
  final String message;

  @override
  String toString() => message;
}
