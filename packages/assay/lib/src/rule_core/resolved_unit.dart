import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type_provider.dart';
import 'package:analyzer/dart/element/type_system.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:meta/meta.dart';

/// One resolved compilation unit, as a rule sees it in either host.
///
/// A rule cannot be given the analyzer's own result type: the analyzer host
/// never hands one to a rule, and that type is not for clients to implement.
/// Each host fills this one from what the analyzer's public API gives it
/// there, so a rule reads the same members in both.
@immutable
final class ResolvedUnit {
  /// Creates the resolved compilation unit of the file at [path].
  const ResolvedUnit({
    required this.path,
    required this.content,
    required this.lineInfo,
    required this.unit,
    required this.libraryElement,
    required this.typeProvider,
    required this.typeSystem,
  });

  /// The resolved compilation unit that the analyzer library returned as
  /// [result].
  factory ResolvedUnit.of(ResolvedUnitResult result) => ResolvedUnit(
    path: result.path,
    content: result.content,
    lineInfo: result.lineInfo,
    unit: result.unit,
    libraryElement: result.libraryElement,
    typeProvider: result.typeProvider,
    typeSystem: result.typeSystem,
  );

  /// The absolute, normalized path of the file.
  final String path;

  /// The text of the file that [unit] was parsed from.
  final String content;

  /// Where the lines of [content] start.
  final LineInfo lineInfo;

  /// The resolved syntax tree of the file.
  final CompilationUnit unit;

  /// The library the file belongs to.
  final LibraryElement libraryElement;

  /// The type provider the file was resolved with.
  final TypeProvider typeProvider;

  /// The type system the file was resolved with.
  final TypeSystem typeSystem;
}
