import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';

/// Reports type arguments of a collection literal or of a constructor
/// call that the place it stands in gives anyway:
/// `final Map<String, int> _prices = <String, int>{};`. The type is
/// written twice and has to be kept the same twice.
///
/// Only a place whose type is exactly the type of the expression counts,
/// since that type is then what inference gives the expression without
/// its type arguments: the initializer of a field or of a top-level
/// variable with a written type, the default value of a parameter with
/// one, the value of an assignment, an argument whose parameter has a
/// type with no type parameter in it, and what a function or a method
/// with a written return type returns, neither `async` nor a generator.
/// A place of a wider type, `final Iterable<int> xs = <int>[]`, is not
/// reported, since without them the expression would get the wider type.
///
/// A local variable is not judged: that the type is written twice there
/// is the SDK lint `omit_local_variable_types`, which keeps the type
/// arguments and drops the type of the variable instead.
///
/// A violation covers the type arguments. Its fix deletes them, where no
/// comment stands in them.
final class InferableTypeArgumentsWrittenOut extends Rule {
  /// Creates the rule.
  const InferableTypeArgumentsWrittenOut();

  @override
  String get name => 'inferable_type_arguments_written_out';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'These type arguments repeat the type the place gives, which '
      'inference reaches without them.';

  @override
  String get howToFix => 'Delete the type arguments.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the type arguments',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final lists = <TypeArgumentList>[];
    unit.unit.accept(_InferableArguments(lists));
    return [for (final list in lists) violationAt(unit, list)];
  }
}

/// Collects the type arguments that the place of their expression gives.
final class _InferableArguments extends RecursiveAstVisitor<void> {
  _InferableArguments(this._lists);

  final List<TypeArgumentList> _lists;

  @override
  void visitListLiteral(ListLiteral node) {
    _judge(node, node.typeArguments);
    super.visitListLiteral(node);
  }

  @override
  void visitSetOrMapLiteral(SetOrMapLiteral node) {
    _judge(node, node.typeArguments);
    super.visitSetOrMapLiteral(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _judge(node, node.constructorName.type.typeArguments);
    super.visitInstanceCreationExpression(node);
  }

  void _judge(Expression node, TypeArgumentList? arguments) {
    if (arguments != null && isGivenByPlace(node)) _lists.add(arguments);
  }
}

/// Whether the place [node] stands in has exactly the static type of
/// [node], so that inference gives [node] that type without type
/// arguments.
bool isGivenByPlace(Expression node) {
  final type = node.staticType;
  if (type == null || type is InvalidType) return false;
  return _typeOfPlace(node) == type;
}

/// The type the place of [node] gives it, or `null` where it is none of
/// the places the rule judges.
DartType? _typeOfPlace(Expression node) => switch (node.parent) {
  VariableDeclaration(:final initializer, :final parent?)
      when initializer == node =>
    _declaredTypeOfNonLocal(parent),
  FormalParameterDefaultClause(
    parent: FormalParameter(:final declaredFragment?),
  ) =>
    declaredFragment.element.type,
  AssignmentExpression(:final rightHandSide, :final operator, :final writeType)
      when rightHandSide == node && operator.lexeme == '=' =>
    writeType,
  ArgumentList() || NamedArgument() => _parameterTypeOf(node),
  ReturnStatement() || ExpressionFunctionBody() => _returnTypeAround(node),
  _ => null,
};

/// The written type of the variables of [list] where they are fields or
/// top-level variables.
DartType? _declaredTypeOfNonLocal(AstNode list) => switch (list) {
  VariableDeclarationList(:final type?, parent: FieldDeclaration()) ||
  VariableDeclarationList(
    :final type?,
    parent: TopLevelVariableDeclaration(),
  ) => type.type,
  _ => null,
};

/// The type of the parameter that the argument [node] is passed to,
/// where that type has no type parameter in it.
DartType? _parameterTypeOf(Expression node) {
  final parameter = node.correspondingParameter;
  if (parameter == null) return null;
  final declared = parameter.baseElement.type;
  return _mentionsTypeParameter(declared) ? null : parameter.type;
}

/// Whether [type] is or has a type parameter anywhere in it.
bool _mentionsTypeParameter(DartType type) => switch (type) {
  TypeParameterType() => true,
  InterfaceType(:final typeArguments) => typeArguments.any(
    _mentionsTypeParameter,
  ),
  RecordType(:final positionalFields, :final namedFields) =>
    positionalFields.any((field) => _mentionsTypeParameter(field.type)) ||
        namedFields.any((field) => _mentionsTypeParameter(field.type)),
  FunctionType() => true,
  _ => false,
};

/// The written return type of the function or method whose body returns
/// [node], where that body is neither `async` nor a generator.
DartType? _returnTypeAround(Expression node) {
  final body = node.thisOrAncestorOfType<FunctionBody>();
  if (body == null || body.isAsynchronous || body.isGenerator) return null;
  final function = body.parent;
  final declared = switch (function) {
    MethodDeclaration(:final returnType) => returnType,
    FunctionExpression(parent: FunctionDeclaration(:final returnType)) =>
      returnType,
    _ => null,
  };
  return declared?.type;
}

/// The type arguments of the violation at [site], or `null` where none
/// are to be deleted there.
TypeArgumentList? _argumentsAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final list = node?.thisOrAncestorOfType<TypeArgumentList>();
  if (list == null || list.offset != site.offset) return null;
  final owner = switch (list.parent) {
    final TypedLiteral literal => literal,
    NamedType(
      parent: ConstructorName(
        parent: final InstanceCreationExpression creation,
      ),
    ) =>
      creation,
    _ => null,
  };
  return owner != null &&
          isGivenByPlace(owner) &&
          !hasCommentBetween(list.leftBracket, list.rightBracket)
      ? list
      : null;
}

bool _isDeletable(FixSite site) => _argumentsAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_argumentsAt(site) case final list?) {
    builder.addDeletion(SourceRange(list.offset, list.length));
  }
}
