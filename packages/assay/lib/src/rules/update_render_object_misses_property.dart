import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/own_member_use.dart';

/// Reports each property that a render object widget gives its render
/// object in `createRenderObject` and never in `updateRenderObject`: when
/// the widget is rebuilt with a new value, the render object keeps the
/// first one.
///
/// The widget is of a class that extends Flutter's `RenderObjectWidget`.
/// What `createRenderObject` returns is read: a constructor call, with a
/// cascade on it or not, or a local variable that starts as one. A property
/// is given by a named argument of the constructor, by an assignment in the
/// cascade, or by an assignment to a property of that variable. It counts
/// only where the render object has a setter of its name, so that it can be
/// updated at all, and where its value reads the widget or the context:
/// a member of the widget class with no target or on `this`, or the
/// parameter of the context. A value that reads neither stays the same.
///
/// `updateRenderObject` gives a property when it assigns it on its render
/// object parameter, directly, in a cascade, through a cast, or on a local
/// variable that starts as the parameter. Where it hands the render object
/// to a call, or calls the `updateRenderObject` it inherits, what it gives
/// is not followed, and nothing is reported. Where the class declares no
/// `updateRenderObject`, every property counts as never given, unless a
/// class of the project that it extends declares one.
///
/// Each violation covers the named argument or the assignment of the
/// property in `createRenderObject`.
final class UpdateRenderObjectMissesProperty extends Rule {
  /// Creates the rule.
  const UpdateRenderObjectMissesProperty();

  @override
  String get name => 'update_render_object_misses_property';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      "This property is given to the render object in 'createRenderObject' "
      "and never in 'updateRenderObject', so the render object keeps its "
      'first value when the widget changes.';

  @override
  String get howToFix =>
      "Set the property on the render object in 'updateRenderObject' as "
      'well.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final missed = <SyntacticEntity>[];
    unit.unit.accept(_RenderObjectWidgetVisitor(missed));
    return [for (final place in missed) violationAt(unit, place)];
  }
}

const _create = 'createRenderObject';
const _update = 'updateRenderObject';

/// One property that `createRenderObject` gives: its name, where it is
/// given and its value.
typedef _Given = ({String name, AstNode place, Expression value});

/// Collects, in source order, the places of the properties that each
/// render object widget gives in `createRenderObject` and never in
/// `updateRenderObject`.
final class _RenderObjectWidgetVisitor extends RecursiveAstVisitor<void> {
  _RenderObjectWidgetVisitor(this._missed);

  final List<SyntacticEntity> _missed;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element == null ||
        !isOrExtendsFlutterClass(element, 'RenderObjectWidget')) {
      return;
    }
    final create = _methodNamed(node, _create);
    if (create == null) return;
    final given = _givenBy(create, element);
    if (given.isEmpty) return;
    final update = _methodNamed(node, _update);
    final Set<String>? updated;
    if (update != null) {
      updated = _UpdatedProperties.of(update);
    } else {
      updated = _inheritsUpdateOfProject(element) ? null : const {};
    }
    if (updated == null) return;
    for (final property in given) {
      if (!updated.contains(property.name)) _missed.add(property.place);
    }
  }

  static MethodDeclaration? _methodNamed(ClassDeclaration node, String name) {
    for (final member in node.body.members) {
      if (member is MethodDeclaration &&
          !member.isStatic &&
          member.name.lexeme == name) {
        return member;
      }
    }
    return null;
  }

  /// Whether a class that [element] extends, and that is no class of the
  /// Flutter framework, declares `updateRenderObject`.
  static bool _inheritsUpdateOfProject(InterfaceElement element) =>
      element.allSupertypes.any(
        (supertype) =>
            !isDeclaredInFlutter(supertype.element) &&
            supertype.element.getMethod(_update) != null,
      );
}

/// The properties that [create] gives the render object it returns, which
/// the render object has a setter for and whose value reads the widget of
/// the class [widget] or the context.
List<_Given> _givenBy(MethodDeclaration create, InterfaceElement widget) {
  final body = create.body;
  final returned = switch (body) {
    ExpressionFunctionBody(:final expression) => expression,
    BlockFunctionBody(:final block) =>
      block.statements.whereType<ReturnStatement>().lastOrNull?.expression,
    _ => null,
  };
  if (returned == null) return const [];
  final given = <_Given>[];
  final renderObject = _addGivenBy(returned.unParenthesized, given);
  final variable = _localNamedBy(returned);
  if (variable != null) body.accept(_VariableAssignments(variable, given));
  final type = variable?.type ?? renderObject?.staticType;
  if (type is! InterfaceType) return const [];
  final context = create.parameters?.parameters.firstOrNull;
  final reads = _WidgetReads(context?.declaredFragment?.element);
  return [
    for (final property in given)
      if (type.lookUpSetter(property.name, widget.library) != null &&
          reads.found(property.value))
        property,
  ];
}

/// Adds to [given] what the constructor call [value] gives, with the
/// cascade on it, and returns the call; `null` when [value] is none.
Expression? _addGivenBy(Expression value, List<_Given> given) {
  final created = value is CascadeExpression ? value.target : value;
  if (created is! InstanceCreationExpression) return null;
  for (final argument in created.argumentList.arguments) {
    if (argument is NamedArgument) {
      given.add((
        name: argument.name.lexeme,
        place: argument,
        value: argument.argumentExpression,
      ));
    }
  }
  if (value is CascadeExpression) {
    for (final section in value.cascadeSections) {
      if (section case AssignmentExpression(
        leftHandSide: PropertyAccess(:final propertyName),
        :final rightHandSide,
      )) {
        given.add((
          name: propertyName.name,
          place: section,
          value: rightHandSide,
        ));
      }
    }
  }
  return created;
}

/// The local variable that [returned] names, or `null`.
LocalVariableElement? _localNamedBy(Expression returned) =>
    switch (returned.unParenthesized) {
      SimpleIdentifier(:final LocalVariableElement element) => element,
      _ => null,
    };

/// Adds to the properties given what one local variable starts as, and the
/// assignments to a property of it.
final class _VariableAssignments extends RecursiveAstVisitor<void> {
  _VariableAssignments(this._variable, this._given);

  final LocalVariableElement _variable;
  final List<_Given> _given;

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final initializer = node.initializer;
    if (node.declaredFragment?.element == _variable && initializer != null) {
      _addGivenBy(initializer.unParenthesized, _given);
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    if (node.leftHandSide case PrefixedIdentifier(
      :final prefix,
      :final identifier,
    ) when prefix.element == _variable) {
      _given.add((
        name: identifier.name,
        place: node,
        value: node.rightHandSide,
      ));
    }
    super.visitAssignmentExpression(node);
  }
}

/// Finds out whether a value reads the widget or the context: a member of
/// an instance of the class with no target or on `this`, or the parameter
/// of the context.
final class _WidgetReads extends RecursiveAstVisitor<void> {
  _WidgetReads(this._context);

  final Element? _context;
  bool _found = false;

  bool found(Expression value) {
    _found = false;
    value.accept(this);
    return _found;
  }

  @override
  void visitThisExpression(ThisExpression node) {
    _found = true;
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final element = node.element;
    if ((element != null && element == _context) || namesOwnMember(node)) {
      _found = true;
    }
  }
}

/// The properties that `updateRenderObject` assigns on its render object.
final class _UpdatedProperties extends RecursiveAstVisitor<void> {
  _UpdatedProperties(this._aliases);

  /// The names of the properties of `update`, or `null` when what it gives
  /// is not followed.
  static Set<String>? of(MethodDeclaration update) {
    final parameter = update.parameters?.parameters.elementAtOrNull(1);
    final element = parameter?.declaredFragment?.element;
    if (element == null) return null;
    final visitor = _UpdatedProperties({element});
    update.body.accept(visitor);
    return visitor._handedOn ? null : visitor._names;
  }

  final Set<Element> _aliases;
  final Set<String> _names = {};
  bool _handedOn = false;

  bool _isRenderObject(Expression? expression) =>
      switch (expression?.unParenthesized) {
        SimpleIdentifier(:final element) => _aliases.contains(element),
        AsExpression(:final expression) => _isRenderObject(expression),
        _ => false,
      };

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element != null && _isRenderObject(node.initializer)) {
      _aliases.add(element);
    } else {
      super.visitVariableDeclaration(node);
    }
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    switch (node.leftHandSide) {
      case PrefixedIdentifier(:final prefix, :final identifier)
          when _isRenderObject(prefix):
        _names.add(identifier.name);
      case PropertyAccess(:final realTarget, :final propertyName)
          when _isRenderObject(realTarget):
        _names.add(propertyName.name);
    }
    super.visitAssignmentExpression(node);
  }

  @override
  void visitArgumentList(ArgumentList node) {
    if (node.arguments.any((a) => _isRenderObject(a.argumentExpression))) {
      _handedOn = true;
    }
    super.visitArgumentList(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.target is SuperExpression && node.methodName.name == _update) {
      _handedOn = true;
    }
    super.visitMethodInvocation(node);
  }
}
