import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports a private exception class that its library creates but never
/// tells apart by its type: `class _QuotaExceeded implements Exception`,
/// created where it is thrown, and caught nowhere in the library with
/// `on _QuotaExceeded` or tested with `is`.
///
/// A thrown object leaves the library; a private name does not. Code
/// outside can only catch everything and read the text of the error, so
/// a failure the library took the trouble to describe gets no type where
/// it is handled. An exception the library catches by its own type is
/// one it keeps inside, for its own control flow, and is not reported.
///
/// An exception class is one that implements `Exception` of `dart:core`.
/// One that also extends or implements a public exception type, such as
/// a `StoreException` of its package or the `SocketException` of
/// `dart:io`, is not reported: code outside catches it by that type. A
/// subclass of `Error` is not reported either: an error marks a mistake
/// in the program, which code is not meant to catch by its type. Every file of
/// the library is searched, the judged file and each part read from its
/// text; a creation counts by the name of the class, and so does a test
/// by type in a `catch` clause, an `is` or a pattern. Where a part cannot
/// be read, nothing is reported.
///
/// A violation covers the name of the class. There is no fix: whether
/// the class should be public, under which name and exported from where,
/// is a choice about the library's interface.
final class PrivateExceptionThrown extends Rule {
  /// Creates the rule.
  const PrivateExceptionThrown();

  @override
  String get name => 'private_exception_thrown';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This exception is private, so code outside its library cannot catch '
      'it by its type.';

  @override
  String get howToFix =>
      'Make the exception class public, or catch it by its type inside the '
      'library.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final exceptions = [
      for (final declaration in unit.unit.declarations)
        if (declaration is ClassDeclaration && _isPrivateException(declaration))
          declaration,
    ];
    if (exceptions.isEmpty) return const [];
    final uses = _usesInLibrary(unit);
    if (uses == null) return const [];
    return [
      for (final exception in exceptions)
        if (uses.escapes(exception.namePart.typeName.lexeme))
          violationAt(unit, exception.namePart.typeName),
    ];
  }
}

/// Whether [declaration] declares a private class that implements the
/// `Exception` of `dart:core` and no public exception type besides it,
/// by which code outside its library could catch it.
bool _isPrivateException(ClassDeclaration declaration) {
  final element = declaration.declaredFragment?.element;
  if (element == null || !element.isPrivate) return false;
  final exceptions = [
    for (final supertype in element.allSupertypes)
      if (_isException(supertype)) supertype.element,
  ];
  return exceptions.any(_isCoreException) &&
      exceptions.every(
        (exception) => exception.isPrivate || _isCoreException(exception),
      );
}

/// Whether [type] is the `Exception` of `dart:core` or implements it.
bool _isException(InterfaceType type) =>
    _isCoreException(type.element) ||
    type.allSupertypes.any((supertype) => _isCoreException(supertype.element));

/// Whether [element] is the `Exception` of `dart:core`.
bool _isCoreException(InterfaceElement element) =>
    element.name == 'Exception' && element.library.isDartCore;

/// The names of classes that the files of the library of [unit] create and
/// test by type, or `null` where one of its files cannot be read.
_Uses? _usesInLibrary(ResolvedUnit unit) {
  final uses = _Uses();
  unit.unit.accept(uses);
  for (final fragment in unit.libraryElement.fragments) {
    if (fragment == unit.unit.declaredFragment) continue;
    if (!fragment.source.exists()) return null;
    parseString(
      content: fragment.source.contents.data,
      throwIfDiagnostics: false,
    ).unit.accept(uses);
  }
  return uses;
}

/// Collects, by name, the classes that the code it visits creates, and
/// those that it tests a value against.
final class _Uses extends RecursiveAstVisitor<void> {
  final Set<String> _created = {};
  final Set<String> _tested = {};

  /// Whether the class named [name] is created and never tested for.
  bool escapes(String name) =>
      _created.contains(name) && !_tested.contains(name);

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _created.add(node.constructorName.type.name.lexeme);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    // Without resolution, `_Failure()` and `_Failure.named()` read as calls.
    _created.add(node.methodName.name);
    if (node.target case SimpleIdentifier(:final name)) _created.add(name);
    super.visitMethodInvocation(node);
  }

  @override
  void visitNamedType(NamedType node) {
    final parent = node.parent;
    if (parent is CatchClause ||
        parent is IsExpression ||
        parent is DartPattern) {
      _tested.add(node.name.lexeme);
    }
    super.visitNamedType(node);
  }
}
