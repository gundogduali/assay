import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:assay_cli/src/cross_file/code_facts.dart';
import 'package:assay_cli/src/cross_file/packages.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:meta/meta.dart';

/// What the cross-file pass collected of one Dart file of a project: the
/// one place where the cross-file checks find what a file holds. A check
/// reads the facts and never the file.
///
/// A check that needs more of a file than is here adds it here, as a
/// field, and to what [FileFacts.of] collects in its one walk over the
/// file, so that the checks still share one pass.
@immutable
final class FileFacts {
  /// Creates the facts of the file at the absolute [path], which a result
  /// names [file].
  const FileFacts({
    required this.path,
    required this.file,
    required this.isExcluded,
    this.whyNotJudged = const [],
    this.reaches = const {},
    this.branches = const {},
    this.declaresMain = false,
    this.code = const CodeFacts(),
  });

  /// Collects the facts of [resolved], a file of the project whose
  /// packages are [packages], as the analyzer resolved it. [whyNotJudged]
  /// says why the file is not judged, and is empty when it is.
  factory FileFacts.of(
    ResolvedUnitResult resolved,
    ProjectPackages packages, {
    required bool isExcluded,
    List<CompileError> whyNotJudged = const [],
  }) {
    final unit = resolved.unit;
    final project = packages.project;
    String? pathOf(String address) => _pathOf(address, resolved, packages);
    return FileFacts(
      path: resolved.path,
      file: project.relativePath(resolved.path),
      isExcluded: isExcluded,
      whyNotJudged: whyNotJudged,
      reaches: {
        for (final directive in unit.directives)
          for (final address in _addressesOf(directive)) ?pathOf(address),
      },
      branches: {
        for (final directive in unit.directives)
          if (directive is NamespaceDirective)
            for (final configuration in directive.configurations)
              if (configuration.uri.stringValue case final address?)
                ?pathOf(address),
      },
      declaresMain: unit.declarations.any(_isMain),
      code: CodeFacts.of(resolved, isOfTheProject: project.contains),
    );
  }

  /// The absolute path of the file.
  final String path;

  /// The path of the file relative to the project root, with forward
  /// slashes: the form a result names a file in.
  final String file;

  /// Whether `assay.exclude` or `analyzer.exclude` covers the file. The
  /// pass reads such a file all the same, so that a use from it counts,
  /// and no result is placed in it.
  final bool isExcluded;

  /// Why the file is not judged: its compile errors, or why it could not
  /// be read. Empty for a file that is judged.
  final List<CompileError> whyNotJudged;

  /// The absolute paths of the Dart files that the file's imports, exports
  /// and parts name, and the one its `part of` names: for an import or an
  /// export that depends on the platform, the file of every branch. A
  /// `dart:` library is not among them, nor an address that names no file.
  final Set<String> reaches;

  /// The absolute paths of the Dart files that a condition of the file's
  /// imports and exports names, as `'web.dart'` in
  /// `import 'io.dart' if (dart.library.js_interop) 'web.dart';`: the
  /// branches that the analyzer does not resolve the file against, so
  /// that no reference of the file goes to what they declare.
  final Set<String> branches;

  /// Whether the file declares a top-level function named `main`.
  final bool declaresMain;

  /// What the file declares and what it refers to.
  final CodeFacts code;

  /// Whether a declaration of the file carries the annotation that keeps it
  /// for the Dart VM, `@pragma('vm:entry-point')`.
  bool get holdsEntryPointAnnotation => code.holdsEntryPointAnnotation;

  /// Whether the file is judged.
  bool get isJudged => whyNotJudged.isEmpty;
}

/// The addresses that [directive] names as they are written: of every
/// branch of an import or an export that depends on the platform.
List<String> _addressesOf(Directive directive) => switch (directive) {
  NamespaceDirective(:final uri, :final configurations) => [
    ?uri.stringValue,
    for (final configuration in configurations) ?configuration.uri.stringValue,
  ],
  PartDirective(:final uri) => [?uri.stringValue],
  PartOfDirective(:final uri?) => [?uri.stringValue],
  LibraryDirective() || PartOfDirective() => const [],
};

/// The absolute path of the file at [address], written in the file that
/// [resolved] is, as the analyzer finds it for that file, or else as
/// [packages] find a `package:` address of a package of the project;
/// `null` for a `dart:` library, and for an address that is not one or
/// names no file.
String? _pathOf(
  String address,
  ResolvedUnitResult resolved,
  ProjectPackages packages,
) {
  final Uri uri;
  try {
    uri = resolved.uri.resolve(address);
  } on FormatException {
    // An address that is not one names no file.
    return null;
  }
  if (uri.isScheme('dart')) return null;
  return resolved.session.uriConverter.uriToPath(uri) ??
      packages.pathOfPackageAddress(uri);
}

bool _isMain(CompilationUnitMember declaration) =>
    declaration is FunctionDeclaration &&
    declaration.name.lexeme == 'main' &&
    !declaration.isGetter &&
    !declaration.isSetter;
