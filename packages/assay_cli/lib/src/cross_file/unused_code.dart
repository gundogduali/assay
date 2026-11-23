import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/cross_file_analysis.dart';
import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/cross_file/declaration_fact.dart';
import 'package:assay_cli/src/cross_file/entry_points.dart';
import 'package:assay_cli/src/cross_file/file_facts.dart';

/// `unused_code`: a declaration that nothing in the project refers to.
///
/// The declarations are those the pass keeps (see [DeclarationKind]): the
/// types, extensions, type aliases, functions and variables of the top
/// level, and the members of a type or an extension. A use from a test
/// counts, and so does a use from generated code; what a declaration
/// refers to from inside itself does not.
///
/// Errs towards silence. Never reported:
///
/// - an entry point: a top-level `main`, `testExecutable` of
///   `flutter_test_config.dart`, `plugin` of `lib/main.dart`;
/// - a declaration that an annotation keeps alive, and every member of a
///   type it keeps, and a constructor that is there to keep a class from
///   being made (see [DeclarationFact.isKeptAlive]);
/// - a member that overrides or implements another, or is overridden or
///   implemented, or that stands in for a member of an interface;
/// - a member named like a member of `Object`, `call`, `toJson` and
///   `fromJson`, which code that is not in the project calls by name;
/// - a declaration whose name is used without an element anywhere in the
///   project: on a value of the type `dynamic`, in a file that does not
///   compile, in a symbol literal;
/// - a value of an enum that is used as a whole;
/// - in a package that has a public API, what its public libraries
///   export, what a library of its `lib/src/` exports of other libraries,
///   and a public member of a public type;
/// - a declaration in a file that is not judged, in a file that
///   `unused_files` reports, in a file that only a condition of an import
///   or an export names (what the project uses goes to the file the
///   analyzer resolves the import to, and the file of the condition
///   stands in for it on another platform), and a member of a type or an
///   extension that is reported itself.
final class UnusedCode implements CrossFileAnalysis {
  /// Creates the check.
  const UnusedCode();

  /// How to fix a result of the check.
  static const howToFix = 'Delete the declaration if nothing needs it.';

  /// What a result of the check says of [declaration].
  static String messageOf(DeclarationFact declaration) =>
      'Nothing in the project refers to the ${declaration.kind.label} '
      '`${declaration.name}`.';

  @override
  CrossFileCheck get check => CrossFileCheck.unusedCode;

  @override
  List<CrossFileFinding> findingsIn(ProjectFacts project) {
    final uses = _Uses(project);
    final reached = reachedFiles(project);
    final seen = <String>{};
    return [
      for (final file in project.files)
        if (file.isJudged && reached.contains(file.path))
          for (final declaration in file.code.declarations)
            if (seen.add(declaration.key) && uses.isUnused(declaration, file))
              CrossFileFinding(
                path: file.path,
                range: declaration.range,
                message: messageOf(declaration),
                howToFix: howToFix,
              ),
    ];
  }
}

/// What the whole project uses, as the check asks it of one declaration.
final class _Uses {
  _Uses(this._project) {
    for (final file in _project.files) {
      _branches.addAll(file.branches);
      final code = file.code;
      _uses.addAll(code.uses);
      _namesWithoutElement.addAll(code.namesWithoutElement);
      _enumsUsedWhole.addAll(code.enumsUsedWhole);
      _linkedMembers.addAll(code.linkedMembers);
      _exports.addAll(_exportsOf(file));
      for (final declaration in code.declarations) {
        _declarations.putIfAbsent(declaration.key, () => declaration);
      }
    }
  }

  /// The names of members that code outside the project calls by name:
  /// those of `Object`, and those that a function value and serialization
  /// to and from JSON are reached through.
  static const _calledByName = {
    'toString',
    'hashCode',
    'noSuchMethod',
    'runtimeType',
    'call',
    'toJson',
    'fromJson',
  };

  final ProjectFacts _project;
  final _uses = <String>{};
  final _namesWithoutElement = <String>{};
  final _enumsUsedWhole = <String>{};
  final _linkedMembers = <String>{};
  final _exports = <String>{};
  final _branches = <String>{};
  final _declarations = <String, DeclarationFact>{};

  /// What [file] exports as part of the public API of its package: all it
  /// exports for a public library of a package that has a public API, and
  /// what it exports of other libraries for another library in the `lib/`
  /// directory of such a package, which another package can import all
  /// the same (as a package does that shares a part of its `lib/src/` with
  /// packages of its own).
  Iterable<String> _exportsOf(FileFacts file) {
    final packages = _project.packages;
    if (packages.packageOf(file.path)?.hasPublicApi != true) return const [];
    if (packages.isPublicLibrary(file.path)) return file.code.exports;
    if (!packages.pathInPackage(file.path).startsWith('lib/')) return const [];
    final own = '${file.path}#';
    return file.code.exports.where((key) => !key.startsWith(own));
  }

  /// Whether [declaration], of [file], is a result: unused, and not a
  /// member of a type or extension that is a result itself, nor in a file
  /// that only a condition of an import or an export names.
  bool isUnused(DeclarationFact declaration, FileFacts file) {
    if (_branches.contains(file.path) || _isUsed(declaration, file)) {
      return false;
    }
    final container = _declarations[declaration.container];
    return container == null || _isUsed(container, file);
  }

  bool _isUsed(DeclarationFact declaration, FileFacts file) =>
      _uses.contains(declaration.key) ||
      _isKeptAlive(declaration) ||
      _namesWithoutElement.contains(declaration.simpleName) ||
      _isEntryPoint(declaration, file) ||
      _isPublicApi(declaration, file);

  bool _isKeptAlive(DeclarationFact declaration) {
    if (declaration.isKeptAlive) return true;
    final container = declaration.container;
    if (container == null) return false;
    return (_declarations[container]?.isKeptAlive ?? false) ||
        _linkedMembers.contains(declaration.key) ||
        _calledByName.contains(declaration.simpleName) ||
        (declaration.kind == DeclarationKind.enumValue &&
            _enumsUsedWhole.contains(container));
  }

  bool _isEntryPoint(DeclarationFact declaration, FileFacts file) {
    if (declaration.container != null) return false;
    final inPackage = _project.packages.pathInPackage(file.path);
    return switch (declaration.simpleName) {
      'main' => declaration.kind == DeclarationKind.function,
      'testExecutable' => inPackage.endsWith('flutter_test_config.dart'),
      'plugin' => inPackage == 'lib/main.dart',
      _ => false,
    };
  }

  /// Whether [declaration], of [file], is part of the public API of a
  /// package that has one (see `DartPackage.hasPublicApi`): exported by one
  /// of its public libraries, or a public member of a public type.
  bool _isPublicApi(DeclarationFact declaration, FileFacts file) {
    if (_project.packages.packageOf(file.path)?.hasPublicApi != true) {
      return false;
    }
    final container = declaration.container;
    if (container == null) return _exports.contains(declaration.key);
    return declaration.isPublic &&
        (_declarations[container]?.isPublic ?? false);
  }
}
