import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/list_item_deletion.dart';

/// Reports the name of a class written before a static field of its own
/// where the place already expects a value of that class:
/// `Job(size: Size.small)` with a parameter of type `Size`, where the dot
/// shorthand `Job(size: .small)` names the same field.
///
/// A dot shorthand looks its name up in the type the place expects, so
/// where that type is the class of the field, the class name says
/// nothing the place does not. A static getter counts as a field, since
/// it reads as one. The values of an enum are not reported: whether to
/// write the name of an enum before its values is left to the writer.
///
/// Only where the language version of the library has dot shorthands,
/// and only in places whose expected type is written in the source: an
/// argument for a parameter declared with the class as its type (not a
/// type parameter), the initializer of a variable or field declared with
/// it, the right side of an assignment to one, a default value of a
/// parameter of it, and what a function or method declared to return it
/// gives with `return` or `=>`, when it is neither `async` nor a
/// generator. The type may be nullable. A class of another name, such as
/// a field of `Colors` for a `Color`, is not the class of the place.
///
/// A violation covers the class name, with its import prefix. Its fix
/// deletes them and keeps the dot, where no comment stands there.
final class StaticFieldWithoutShorthand extends Rule {
  /// Creates the rule.
  const StaticFieldWithoutShorthand();

  @override
  String get name => 'static_field_without_shorthand';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'The place already expects this class, so its name before the static '
      'field repeats it.';

  @override
  String get howToFix =>
      "Write the dot shorthand: delete the class name and keep the '.'.";

  @override
  RuleFix get fix => const RuleFix(
    description: 'Use the dot shorthand',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (!unit.unit.featureSet.isEnabled(.dot_shorthands)) {
      return const [];
    }
    final names = <AstNode>[];
    unit.unit.accept(_NamedStaticFields(names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the class name, with its import prefix, of each read of a
/// static field that the place makes needless.
final class _NamedStaticFields extends RecursiveAstVisitor<void> {
  _NamedStaticFields(this._names);

  final List<AstNode> _names;

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    final owner = node.prefix.element;
    if (owner is InterfaceElement &&
        _isStaticFieldOf(node.identifier.element, owner) &&
        _expects(node, owner)) {
      _names.add(node.prefix);
    }
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    final target = node.target;
    if (target is PrefixedIdentifier &&
        target.prefix.element is PrefixElement &&
        !node.isCascaded &&
        node.operator.type == TokenType.PERIOD) {
      final owner = target.identifier.element;
      if (owner is InterfaceElement &&
          _isStaticFieldOf(node.propertyName.element, owner) &&
          _expects(node, owner)) {
        _names.add(target);
      }
    }
    super.visitPropertyAccess(node);
  }
}

/// Whether [element] is a static field or getter that [owner], a class
/// but no enum, declares.
bool _isStaticFieldOf(Element? element, InterfaceElement owner) =>
    owner is! EnumElement &&
    element is GetterElement &&
    element.isStatic &&
    element.enclosingElement == owner;

/// Whether the place of [read] expects a value of [owner].
bool _expects(Expression read, InterfaceElement owner) {
  final expected = _expectedTypeOf(read);
  return expected is InterfaceType && expected.element == owner;
}

/// The type that the place of [read] expects as it is written, or `null`
/// where the place is none of those the rule looks at.
DartType? _expectedTypeOf(Expression read) => switch (read.parent) {
  ArgumentList() => _declaredTypeOf(read.correspondingParameter),
  NamedArgument(:final correspondingParameter) => _declaredTypeOf(
    correspondingParameter,
  ),
  VariableDeclaration(:final initializer, :final parent)
      when initializer == read && parent is VariableDeclarationList =>
    parent.type?.type,
  AssignmentExpression(:final rightHandSide, :final operator, :final writeType)
      when rightHandSide == read && operator.type == TokenType.EQ =>
    writeType,
  FormalParameterDefaultClause(
    :final value,
    parent: FormalParameter(:final declaredFragment),
  )
      when value == read =>
    declaredFragment?.element.type,
  ReturnStatement() || ExpressionFunctionBody() => _returnTypeAround(read),
  _ => null,
};

/// The type that [parameter] is declared with in its own declaration,
/// before any type argument takes the place of a type parameter in it.
DartType? _declaredTypeOf(FormalParameterElement? parameter) =>
    parameter?.baseElement.type;

/// The return type written for the function or method whose body gives
/// [read], or `null` where there is none or the body is `async` or a
/// generator.
DartType? _returnTypeAround(Expression read) {
  final body = read.thisOrAncestorOfType<FunctionBody>();
  if (body == null || body.isAsynchronous || body.isGenerator) return null;
  final written = switch (body.parent) {
    MethodDeclaration(:final returnType) => returnType,
    FunctionExpression(parent: FunctionDeclaration(:final returnType)) =>
      returnType,
    _ => null,
  };
  return written?.type;
}

/// What a fix deletes at the violation at [site]: the class name with its
/// import prefix, up to the period, or `null` where nothing can be.
SourceRange? _deletionAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(offset: site.offset);
  final inner = node?.thisOrAncestorOfType<PrefixedIdentifier>();
  final period = switch ((inner, inner?.parent)) {
    (
      final PrefixedIdentifier inner?,
      PropertyAccess(:final target, :final operator),
    )
        when target == inner && inner.prefix.element is PrefixElement =>
      operator,
    (final PrefixedIdentifier inner?, _) => inner.period,
    _ => null,
  };
  if (inner == null || period == null || inner.offset != site.offset) {
    return null;
  }
  final range = SourceRange(inner.offset, period.offset - inner.offset);
  return hasCommentInside(range, inner.beginToken) ? null : range;
}

bool _isDeletable(FixSite site) => _deletionAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_deletionAt(site) case final range?) builder.addDeletion(range);
}
