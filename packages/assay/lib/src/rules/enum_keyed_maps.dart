/// The maps of a compilation unit that are written as a literal whose keys
/// are constants of one enum, with some of its constants left out, and
/// that nothing changes after.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';

/// A map literal keyed by constants of [enumeration] that lacks some.
final class EnumKeyedMap {
  const EnumKeyedMap(this.name, this.enumeration, this.missing);

  /// The name of the variable that holds the map.
  final String name;

  /// The enum whose constants are the keys.
  final EnumElement enumeration;

  /// The constants of [enumeration] that are no key, in their order.
  final List<FieldElement> missing;
}

/// The maps of [unit] keyed by constants of one enum that lack some, each
/// by the variable that holds it and stays as written: a `const` one, or a
/// `final` local, or a `final` private field or top-level variable of a
/// library of one file, that is only read.
Map<Element, EnumKeyedMap> incompleteEnumMapsOf(ResolvedUnit unit) {
  final found = <Element, EnumKeyedMap>{};
  final notConst = <Element>{};
  unit.unit.accept(_Declarations(found, notConst));
  if (found.isEmpty) return found;
  // Another file of the library may change a field or a top-level variable.
  final isOneFile = unit.libraryElement.fragments.length == 1;
  found.removeWhere(
    (variable, _) =>
        notConst.contains(variable) &&
        variable is! LocalVariableElement &&
        !isOneFile,
  );
  final changed = {
    for (final variable in notConst)
      if (found.containsKey(variable)) variable,
  };
  if (changed.isNotEmpty) unit.unit.accept(_Changes(changed));
  return found..removeWhere((variable, _) => changed.contains(variable));
}

/// The variable that [expression] names, read as a whole: a name, or a
/// name on `this` or on a prefix.
Element? variableNamedBy(Expression expression) {
  final element = switch (expression.unParenthesized) {
    SimpleIdentifier(:final element) => element,
    PrefixedIdentifier(:final identifier) => identifier.element,
    PropertyAccess(:final target, :final propertyName)
        when target is ThisExpression =>
      propertyName.element,
    _ => null,
  };
  return switch (element) {
    PropertyAccessorElement(:final variable, :final isOriginVariable)
        when isOriginVariable =>
      variable,
    LocalVariableElement() => element,
    _ => null,
  };
}

/// The constant of an enum that [expression] names, or `null`.
FieldElement? enumConstantNamedBy(Expression expression) {
  final element = switch (expression.unParenthesized) {
    SimpleIdentifier(:final element) => element,
    PrefixedIdentifier(:final identifier) => identifier.element,
    PropertyAccess(:final propertyName) => propertyName.element,
    DotShorthandPropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  final constant = switch (element) {
    PropertyAccessorElement(:final variable) => variable,
    _ => element,
  };
  return constant is FieldElement && constant.isEnumConstant ? constant : null;
}

/// Collects each declared variable whose value is an incomplete map keyed
/// by enum constants, and those of them that are not `const`.
final class _Declarations extends RecursiveAstVisitor<void> {
  _Declarations(this._found, this._notConst);

  final Map<Element, EnumKeyedMap> _found;
  final Set<Element> _notConst;

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final variable = node.declaredFragment?.element;
    final value = node.initializer?.unParenthesized;
    final list = node.parent;
    if (variable != null &&
        value is SetOrMapLiteral &&
        list is VariableDeclarationList &&
        _staysInView(variable, node, list)) {
      final map = _incompleteMapOf(node.name.lexeme, value);
      if (map != null) {
        _found[variable] = map;
        if (!list.isConst) _notConst.add(variable);
      }
    }
    super.visitVariableDeclaration(node);
  }

  /// Whether [variable], declared by [node] in [list], is one whose writes
  /// the library can see: a `const` one, or a `final` local or private one.
  static bool _staysInView(
    Element variable,
    VariableDeclaration node,
    VariableDeclarationList list,
  ) =>
      list.isConst ||
      (list.isFinal &&
          (variable is LocalVariableElement ||
              node.name.lexeme.startsWith('_')));
}

/// The map that [literal] is, where it is a map whose keys are constants
/// of one enum that leave some out; `null` otherwise.
EnumKeyedMap? _incompleteMapOf(String name, SetOrMapLiteral literal) {
  final keys = _enumKeysOf(literal);
  final enumeration = keys?.firstOrNull?.enclosingElement;
  if (keys == null ||
      enumeration is! EnumElement ||
      keys.any((key) => key.enclosingElement != enumeration)) {
    return null;
  }
  final missing = [
    for (final constant in enumeration.fields)
      if (constant.isEnumConstant && !keys.contains(constant)) constant,
  ];
  return missing.isEmpty ? null : EnumKeyedMap(name, enumeration, missing);
}

/// The enum constants that are the keys of [literal], or `null` where it
/// is no map, is empty, or has an element that is no entry keyed by one.
Set<FieldElement>? _enumKeysOf(SetOrMapLiteral literal) {
  if (!literal.isMap || literal.elements.isEmpty) return null;
  final keys = <FieldElement>{};
  for (final element in literal.elements) {
    final key = element is MapLiteralEntry
        ? enumConstantNamedBy(element.key)
        : null;
    if (key == null) return null;
    keys.add(key);
  }
  return keys;
}

/// The members of a map that only read it.
const _readingMembers = {
  'containsKey',
  'containsValue',
  'keys',
  'values',
  'entries',
  'length',
  'isEmpty',
  'isNotEmpty',
  'forEach',
  'map',
  'toString',
  'hashCode',
  'runtimeType',
};

/// Keeps in its set only the variables that some use may change: a use
/// other than a read through an index or a member that only reads.
final class _Changes extends RecursiveAstVisitor<void> {
  _Changes(this._candidates) : _readOnly = {..._candidates};

  final Set<Element> _candidates;
  final Set<Element> _readOnly;

  @override
  void visitCompilationUnit(CompilationUnit node) {
    super.visitCompilationUnit(node);
    _candidates.removeAll(_readOnly);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final variable = variableNamedBy(node);
    if (variable == null || !_candidates.contains(variable)) return;
    if (!_onlyReads(_wholeUse(node))) _readOnly.remove(variable);
  }

  /// The expression that uses the variable: the name, or the name on
  /// `this` or on a prefix.
  static Expression _wholeUse(SimpleIdentifier node) => switch (node.parent) {
    final PrefixedIdentifier parent when identical(parent.identifier, node) =>
      parent,
    final PropertyAccess parent
        when identical(parent.propertyName, node) &&
            parent.target is ThisExpression =>
      parent,
    _ => node,
  };

  /// Whether the place of [use] only reads the map.
  static bool _onlyReads(Expression use) => switch (use.parent) {
    final IndexExpression index when identical(index.target, use) =>
      !index.inSetterContext(),
    PropertyAccess(:final target, :final propertyName)
        when identical(target, use) =>
      _readingMembers.contains(propertyName.name),
    PrefixedIdentifier(:final prefix, :final identifier)
        when identical(prefix, use) =>
      _readingMembers.contains(identifier.name),
    MethodInvocation(:final target, :final methodName)
        when identical(target, use) =>
      _readingMembers.contains(methodName.name),
    _ => false,
  };
}
