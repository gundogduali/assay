import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/dart/element/type_system.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// Reports two kinds of types whose values can be swapped without a word
/// from the analyzer:
///
/// - a record type with two or more positional fields of the same type,
///   nullable or not, written in a public type alias or in the signature
///   of a public declaration: its return type, the type of a parameter, or
///   the type of a public field or variable. `(double, double)` read as
///   latitude and longitude, with `$1` taken for the one written second;
/// - a public alias of a function type with two or more positional
///   parameters of the same type, a parameter typed by a type parameter
///   not counted: `typedef Move = void Function(int from, int to);`, but
///   not `Comparator<T>`.
///
/// A declaration is public when its name is, and so is the name of the
/// class, mixin, enum, extension type or extension that declares it. A
/// record type in a body or an initializer, of a local variable, or of a
/// private declaration is left alone, and so are named fields and named
/// parameters.
///
/// A record type whose repeated positional fields are typed by a type
/// parameter, `typedef Pair<T> = (T, T);`, is left alone as well, as the
/// parameters of a function type are.
///
/// A violation covers the record type, or the name of the alias of the
/// function type. A declaration is reported once, at the first of these it
/// holds, the name of an alias before the record types in it: a use of an
/// alias is not reported.
final class SameTypePositionalFields extends Rule {
  /// Creates the rule.
  const SameTypePositionalFields();

  @override
  String get name => 'same_type_positional_fields';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'Two positional fields or parameters here have the same type, so '
      'their values can be swapped and the code still compiles.';

  @override
  String get howToFix =>
      "Name the fields of the record, such as '({double lat, double lng})', "
      'or make the parameters named.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final records = <SyntacticEntity>[];
    final aliases = <SyntacticEntity>[];
    unit.unit.accept(_SwappableTypes(records, aliases, unit.typeSystem));
    return [
      for (final record in records)
        saying(
          violationAt(unit, record),
          message:
              'Two positional fields of this record have the same type, so '
              'their values can be swapped and the code still compiles.',
          howToFix: "Name the fields, such as '({double lat, double lng})'.",
        ),
      for (final alias in aliases)
        saying(
          violationAt(unit, alias),
          message:
              'Two positional parameters of this function type have the '
              'same type, so the arguments can be swapped and the code '
              'still compiles.',
          howToFix: 'Make the parameters named.',
        ),
    ];
  }
}

/// Collects each record type in a public signature, and the name of each
/// public alias of a function type, whose positional fields or parameters
/// repeat a type.
final class _SwappableTypes extends RecursiveAstVisitor<void> {
  _SwappableTypes(this._records, this._aliases, this._types);

  final List<SyntacticEntity> _records;
  final List<SyntacticEntity> _aliases;
  final TypeSystem _types;

  /// The declarations reported already, each once.
  final Set<AstNode> _reported = {};

  @override
  void visitRecordTypeAnnotation(RecordTypeAnnotation node) {
    final types = [
      for (final field in node.positionalFields)
        if (field.type.type is! TypeParameterType) field.type.type,
    ];
    if (_repeatsAType(types) &&
        _isInPublicSignature(node) &&
        _reported.add(_declarationOf(node))) {
      _records.add(node);
    }
    super.visitRecordTypeAnnotation(node);
  }

  @override
  void visitGenericTypeAlias(GenericTypeAlias node) {
    final function = node.functionType;
    if (function != null && !_isPrivate(node.name.lexeme)) {
      _judgeAlias(node, function.parameters);
    }
    super.visitGenericTypeAlias(node);
  }

  @override
  void visitFunctionTypeAlias(FunctionTypeAlias node) {
    if (!_isPrivate(node.name.lexeme)) _judgeAlias(node, node.parameters);
    super.visitFunctionTypeAlias(node);
  }

  void _judgeAlias(TypeAlias alias, FormalParameterList parameters) {
    final types = [
      for (final parameter in parameters.parameters)
        if (parameter.isPositional) parameter.declaredFragment?.element.type,
    ];
    final repeated = _repeatsAType([
      for (final type in types)
        if (type is! TypeParameterType) type,
    ]);
    if (repeated && _reported.add(alias)) _aliases.add(alias.name);
  }

  /// Whether two of [types] are the same type, nullable or not.
  bool _repeatsAType(List<DartType?> types) {
    final seen = <DartType>[];
    for (final type in types) {
      if (type == null) continue;
      final bare = _types.promoteToNonNull(type);
      if (seen.contains(bare)) return true;
      seen.add(bare);
    }
    return false;
  }
}

/// The declaration whose signature holds [record]: a type alias, a
/// function, a method, a constructor, or the declaration of fields or
/// variables; [record] itself where none holds it.
AstNode _declarationOf(RecordTypeAnnotation record) =>
    record.thisOrAncestorMatching(
      (node) =>
          node is TypeAlias ||
          node is FunctionDeclaration ||
          node is MethodDeclaration ||
          node is ConstructorDeclaration ||
          node is PrimaryConstructorDeclaration ||
          node is FieldDeclaration ||
          node is TopLevelVariableDeclaration,
    ) ??
    record;

/// Whether [record] is written in a public type alias, or in the return
/// type, the type of a parameter or the type of a field or a variable of a
/// public declaration, outside any body and initializer.
bool _isInPublicSignature(RecordTypeAnnotation record) {
  AstNode child = record;
  var owner = record.parent;
  while (owner != null && _isPartOfAType(owner)) {
    child = owner;
    owner = owner.parent;
  }
  return owner != null && _isPublicSignatureOf(owner, child);
}

/// Whether [owner], the node around a type that holds it, is a public type
/// alias or a public declaration whose signature has the type: its return
/// type, the type of a parameter, or [typed], where [owner] declares
/// fields or variables of the type [typed].
bool _isPublicSignatureOf(AstNode owner, AstNode typed) => switch (owner) {
  TypeAlias(:final name) => !_isPrivate(name.lexeme),
  FunctionExpression(:final FunctionDeclaration parent) => _isPublicFunction(
    parent,
  ),
  final FunctionDeclaration function => _isPublicFunction(function),
  MethodDeclaration() ||
  ConstructorDeclaration() => _isPublic(_declaredBy(owner)),
  final PrimaryConstructorDeclaration constructor => _isPublicPrimary(
    constructor,
  ),
  VariableDeclarationList(:final type, :final variables, :final parent) =>
    type == typed && _hasPublicVariable(variables, parent),
  _ => false,
};

/// Whether [node] is a part of a type written in a signature: a type, its
/// type arguments, a field of a record type, or a parameter of a function
/// type, a function or a constructor, with its own type parameters.
bool _isPartOfAType(AstNode node) =>
    node is TypeAnnotation ||
    node is TypeArgumentList ||
    node is RecordTypeAnnotationField ||
    node is RecordTypeAnnotationNamedFields ||
    node is FormalParameter ||
    node is FormalParameterList ||
    node is TypeParameter ||
    node is TypeParameterList;

/// Whether [function] is a public function at the top level, and not a
/// function declared in a body.
bool _isPublicFunction(FunctionDeclaration function) =>
    function.parent is! FunctionDeclarationStatement &&
    _isPublic(function.declaredFragment?.element);

/// Whether one of [variables] is public, where they are fields or
/// variables at the top level declared by [declaration].
bool _hasPublicVariable(
  List<VariableDeclaration> variables,
  AstNode? declaration,
) =>
    (declaration is FieldDeclaration ||
        declaration is TopLevelVariableDeclaration) &&
    variables.any((variable) => _isPublic(variable.declaredFragment?.element));

/// Whether [constructor], the primary constructor of a class or an
/// extension type, is public.
bool _isPublicPrimary(PrimaryConstructorDeclaration constructor) {
  final named = constructor.constructorName?.name.lexeme;
  final declaration = constructor.parent;
  return (named == null || !_isPrivate(named)) &&
      declaration != null &&
      _isPublic(_declaredBy(declaration));
}

/// The element that [declaration] declares, where it is a method, a
/// constructor, a class or an extension type.
Element? _declaredBy(AstNode declaration) => switch (declaration) {
  MethodDeclaration(:final declaredFragment) => declaredFragment?.element,
  ConstructorDeclaration(:final declaredFragment) => declaredFragment?.element,
  ClassDeclaration(:final declaredFragment) => declaredFragment?.element,
  ExtensionTypeDeclaration(:final declaredFragment) =>
    declaredFragment?.element,
  _ => null,
};

/// Whether [element] and every declaration around it, up to its library,
/// have a public name. An extension without a name is private to its
/// library.
bool _isPublic(Element? element) {
  for (
    var current = element;
    current != null;
    current = current.enclosingElement
  ) {
    if (current is LibraryElement) return true;
    final name = current.name;
    if (name == null || _isPrivate(name)) return false;
  }
  return false;
}

bool _isPrivate(String name) => Identifier.isPrivateName(name);
