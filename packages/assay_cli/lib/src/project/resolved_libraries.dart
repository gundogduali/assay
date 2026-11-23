import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/session.dart';

/// The Dart files of a project as the analyzer resolves them: each library
/// as a whole, once, and not once for each of its parts.
///
/// The analyzer resolves a part with the library it is part of, so asking
/// it for each file of a library of many parts on its own resolves the
/// library once for each of them. The units of a library that was resolved
/// are kept until each has been asked for once, and no longer, so that no
/// more is held than one pass over the files needs.
final class ResolvedLibraries {
  final _pending = <String, ResolvedUnitResult>{};

  /// The resolved compilation unit of the Dart file at the absolute
  /// [path], in [session].
  ///
  /// Throws a [StateError] when the analyzer cannot resolve the file.
  Future<ResolvedUnitResult> resolve(
    AnalysisSession session,
    String path,
  ) async {
    if (_pending.remove(path) case final unit?) return unit;
    final library = await session.getResolvedLibraryContaining(path);
    if (library is ResolvedLibraryResult) {
      ResolvedUnitResult? asked;
      for (final unit in library.units) {
        if (unit.path == path) {
          asked = unit;
        } else {
          _pending[unit.path] = unit;
        }
      }
      if (asked != null) return asked;
    }
    final result = await session.getResolvedUnit(path);
    if (result is ResolvedUnitResult) return result;
    throw StateError('The analyzer did not resolve $path: $result');
  }

  /// Forgets every unit kept, once a file the analyzer reads has changed.
  void forget() => _pending.clear();
}
