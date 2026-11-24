import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each getter that only reads a field, and each setter that only
/// writes one, where the field is named for another member of the class:
/// `int get height => _width;` in a class that has `_height`, or that has
/// `width` as well.
///
/// Names are compared without their leading underscores, so `_width` is
/// named like `width`. An accessor is reported when the field it reads or
/// writes is named otherwise than the accessor, and either the class has
/// another field named like the accessor, which the accessor leaves
/// unused, or the field is named like another member of the class. Both
/// are what a copied accessor whose field was not renamed looks like.
///
/// It does not report an accessor whose field has a name of its own,
/// `List<T> get items => _list;`, an accessor that computes its value, and
/// an accessor marked as deprecated, which is how an old name is kept for
/// the member that replaces it.
///
/// A violation covers the name of the accessor.
final class AccessorReadsOtherField extends Rule {
  /// Creates the rule.
  const AccessorReadsOtherField();

  @override
  String get name => 'accessor_reads_other_field';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This accessor reads or writes a field named for another member of the '
      'class, as a copied accessor whose field was not renamed does.';

  @override
  String get howToFix =>
      'Read or write the field that belongs to this accessor, or rename the '
      'field or the accessor so that their names agree.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <Token>[];
    unit.unit.accept(_OtherFieldCollector(names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the name of each accessor that reads or writes a field named
/// for another member.
final class _OtherFieldCollector extends RecursiveAstVisitor<void> {
  _OtherFieldCollector(this._names);

  final List<Token> _names;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    _judge(node.body.members);
    super.visitClassDeclaration(node);
  }

  @override
  void visitMixinDeclaration(MixinDeclaration node) {
    _judge(node.body.members);
    super.visitMixinDeclaration(node);
  }

  @override
  void visitEnumDeclaration(EnumDeclaration node) {
    _judge(node.body.members);
    super.visitEnumDeclaration(node);
  }

  void _judge(List<ClassMember> members) {
    final fields = _fieldNamesOf(members);
    final memberNames = {...fields, ..._accessorNamesOf(members)};
    for (final member in members) {
      if (member is! MethodDeclaration || _isDeprecated(member)) continue;
      final field = _fieldOf(member);
      if (field == null) continue;
      final own = _bare(member.name.lexeme);
      final used = _bare(field);
      if (own == used) continue;
      final ownFieldUnused = fields.any(
        (name) => name != field && _bare(name) == own,
      );
      final fieldOfAnother = memberNames.any(
        (name) => name != field && _bare(name) == used,
      );
      if (ownFieldUnused || fieldOfAnother) _names.add(member.name);
    }
  }

  static Set<String> _fieldNamesOf(List<ClassMember> members) => {
    for (final member in members)
      if (member is FieldDeclaration)
        for (final variable in member.fields.variables) variable.name.lexeme,
  };

  static Set<String> _accessorNamesOf(List<ClassMember> members) => {
    for (final member in members)
      if (member is MethodDeclaration && (member.isGetter || member.isSetter))
        member.name.lexeme,
  };

  static bool _isDeprecated(MethodDeclaration member) =>
      member.declaredFragment?.element.metadata.hasDeprecated ?? false;

  /// The name of the field of this class that the accessor [member] does
  /// nothing but read, or write with its parameter, or `null` where it is
  /// no such accessor.
  static String? _fieldOf(MethodDeclaration member) {
    if (member.isGetter) return _readField(_onlyExpressionOf(member.body));
    if (!member.isSetter) return null;
    final parameter = member.parameters?.parameters.singleOrNull;
    final assignment = _onlyExpressionOf(member.body);
    if (parameter == null ||
        assignment is! AssignmentExpression ||
        assignment.operator.type != TokenType.EQ) {
      return null;
    }
    final value = assignment.rightHandSide.unParenthesized;
    final isParameter =
        value is SimpleIdentifier &&
        value.element == parameter.declaredFragment?.element;
    final written = assignment.writeElement;
    return isParameter && written is SetterElement && _isOwnField(written)
        ? written.variable.name
        : null;
  }

  /// The one expression of [body]: that of an arrow, of a single `return`
  /// or of a single expression statement; `null` for any other body.
  static Expression? _onlyExpressionOf(FunctionBody body) => switch (body) {
    ExpressionFunctionBody(:final expression) => expression,
    BlockFunctionBody(
      block: Block(statements: [ReturnStatement(:final expression)]),
    ) =>
      expression,
    BlockFunctionBody(
      block: Block(statements: [ExpressionStatement(:final expression)]),
    ) =>
      expression,
    _ => null,
  };

  /// The name of the field of this class that [expression] reads, as `x` or
  /// `this.x`, or `null` where it reads none.
  static String? _readField(Expression? expression) {
    final name = switch (expression?.unParenthesized) {
      final SimpleIdentifier identifier => identifier,
      PropertyAccess(:final target?, :final propertyName)
          when target is ThisExpression =>
        propertyName,
      _ => null,
    };
    final getter = name?.element;
    return getter is GetterElement && _isOwnField(getter)
        ? getter.variable.name
        : null;
  }

  /// Whether [accessor] is the implicit getter or setter of an instance or
  /// static field of a class, a mixin or an enum.
  static bool _isOwnField(PropertyAccessorElement accessor) =>
      accessor.isOriginVariable && accessor.variable is FieldElement;

  /// [name] without its leading underscores.
  static String _bare(String name) => name.replaceFirst(RegExp('^_+'), '');
}
