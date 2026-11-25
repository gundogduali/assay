import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/cross_file/declaration_fact.dart';
import 'package:assay_cli/src/cross_file/file_facts.dart';
import 'package:assay_cli/src/cross_file/sdk_unused_code.dart';

/// What the whole project uses, as a cross-file check asks it of one
/// declaration, and what may reach a declaration from where the pass
/// cannot see: the rules that `unused_code` and `unnecessary_nullable`
/// share.
final class ProjectUses {
  /// Gathers what every file of [_project] uses.
  ProjectUses(this._project) {
    for (final file in _project.files) {
      _branches.addAll(file.branches);
      final code = file.code;
      _uses.addAll(code.uses);
      _usesSeenBySdk.addAll(code.usesSeenBySdk);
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
  final _usesSeenBySdk = <String>{};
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

  /// Whether [declaration], of [file], is a result of `unused_code`:
  /// unused, and not a member of a type or extension that is a result
  /// itself, nor in a file that only a condition of an import or an export
  /// names.
  bool isUnused(DeclarationFact declaration, FileFacts file) {
    if (isBranch(file) || _isUsed(declaration, file)) {
      return false;
    }
    final container = _declarations[declaration.container];
    return container == null || _isUsed(container, file);
  }

  /// The warning of the analyzer that reports [declaration] at its name,
  /// where it is a result of `unused_code`: the warning that reports a
  /// declaration of its kind and place, unless the analyzer's own count of
  /// uses, unlike the pass, sees a use of it.
  SdkDiagnostic? sdkDiagnosticOf(DeclarationFact declaration) =>
      _usesSeenBySdk.contains(sdkKeyOf(declaration))
      ? null
      : declaration.reportedBySdk;

  /// Whether [file] is named only by a condition of an import or an
  /// export: what the project uses goes to the file the analyzer resolves
  /// the import to, and this one stands in for it on another platform.
  bool isBranch(FileFacts file) => _branches.contains(file.path);

  /// Whether [declaration], of [file], may be reached from where the pass
  /// cannot see: it is kept alive by an annotation, linked to another
  /// member of its name in a hierarchy or called by its name from outside
  /// the project, its name is used without an element, it is an entry
  /// point, or it is part of the public API of its package.
  bool isReachedUnseen(DeclarationFact declaration, FileFacts file) =>
      _isKeptAlive(declaration) ||
      isNamedWithoutElement(declaration.simpleName) ||
      _isEntryPoint(declaration, file) ||
      isPublicApi(declaration, file);

  /// Whether the project uses [name] without the analyzer knowing what it
  /// names.
  bool isNamedWithoutElement(String name) =>
      _namesWithoutElement.contains(name);

  /// The declaration known by [key], when the pass keeps one.
  DeclarationFact? declarationOf(String? key) => _declarations[key];

  bool _isUsed(DeclarationFact declaration, FileFacts file) =>
      _uses.contains(declaration.key) || isReachedUnseen(declaration, file);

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
  bool isPublicApi(DeclarationFact declaration, FileFacts file) {
    if (_project.packages.packageOf(file.path)?.hasPublicApi != true) {
      return false;
    }
    final container = declaration.container;
    if (container == null) return _exports.contains(declaration.key);
    return declaration.isPublic &&
        (_declarations[container]?.isPublic ?? false);
  }
}
