import 'package:meta/meta.dart';

/// One thing that is wrong with the corpus.
@immutable
final class CorpusProblem {
  /// Creates a problem at [path].
  const CorpusProblem({required this.path, required this.message});

  /// The file or directory the problem is at, relative to the corpus root,
  /// with forward slashes.
  final String path;

  /// What is wrong and what is expected, in one line.
  final String message;

  @override
  String toString() => '$path: $message';
}
