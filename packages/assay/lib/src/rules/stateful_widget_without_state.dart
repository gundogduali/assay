import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Reports each `StatefulWidget` whose `State` holds no state: the widget
/// costs a state object and an element of its own for what a
/// `StatelessWidget` builds as well.
///
/// The widget is of a class, not abstract, that extends Flutter's
/// `StatefulWidget`, whose `createState` returns a constructor call of a
/// class declared in the same file. That state class is looked at, and the
/// widget is reported, when the state class
///
/// - extends Flutter's `State` itself, and is not abstract;
/// - takes no mixin, since a mixin such as a ticker provider or the keep
///   alive of a list needs a state;
/// - declares no field of an instance;
/// - overrides none of the methods of the life of a state: `initState`,
///   `didChangeDependencies`, `didUpdateWidget`, `activate`, `deactivate`,
///   `reassemble` and `dispose`;
/// - calls no `setState` and reads no `mounted`;
/// - is private to its library, and is named as a type nowhere in the file
///   outside its own declaration and the `createState` of the widget, as a
///   `GlobalKey` of it is, and nowhere in another part of the library. A
///   public state class may be named by another library.
///
/// Each violation covers the name of the widget class.
final class StatefulWidgetWithoutState extends Rule {
  /// Creates the rule.
  const StatefulWidgetWithoutState();

  @override
  String get name => 'stateful_widget_without_state';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      'The State of this StatefulWidget holds no state: no field, no '
      "lifecycle method, no 'setState', so the widget could be stateless.";

  @override
  String get howToFix =>
      'Make it a StatelessWidget whose build is the build of its State.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final classes = {
      for (final declaration
          in unit.unit.declarations.whereType<ClassDeclaration>())
        ?declaration.declaredFragment?.element: declaration,
    };
    final types = _TypeNames(unit);
    unit.unit.accept(types);
    return [
      for (final widget in classes.values)
        if (_isStateless(widget, classes, types))
          violationAt(unit, widget.namePart.typeName),
    ];
  }
}

/// The methods of the life of a state.
const _lifecycleMethods = {
  'initState',
  'didChangeDependencies',
  'didUpdateWidget',
  'activate',
  'deactivate',
  'reassemble',
  'dispose',
};

/// Whether [widget] is a stateful widget whose state, declared among
/// [classes], holds no state, where [types] are the type names of the file.
bool _isStateless(
  ClassDeclaration widget,
  Map<ClassElement, ClassDeclaration> classes,
  _TypeNames types,
) {
  final element = widget.declaredFragment?.element;
  if (element == null ||
      element.isAbstract ||
      !isOrExtendsFlutterClass(element, 'StatefulWidget')) {
    return false;
  }
  final createState = widget.body.members
      .whereType<MethodDeclaration>()
      .where((method) => method.name.lexeme == 'createState')
      .firstOrNull;
  final created = _createdBy(createState);
  if (createState == null || created == null) return false;
  final stateElement = created.constructorName.type.element;
  final state = classes[stateElement];
  if (state == null ||
      stateElement is! ClassElement ||
      !stateElement.isPrivate) {
    return false;
  }
  return _holdsNoState(state, stateElement) &&
      !types.namesOutside(stateElement, [state, createState]);
}

/// The constructor call that [createState] returns, or `null` where it
/// returns anything else.
InstanceCreationExpression? _createdBy(MethodDeclaration? createState) =>
    switch (createState?.body) {
      ExpressionFunctionBody(:final expression) ||
      BlockFunctionBody(
        block: Block(statements: [ReturnStatement(:final expression?)]),
      ) => switch (expression.unParenthesized) {
        final InstanceCreationExpression created => created,
        _ => null,
      },
      _ => null,
    };

bool _holdsNoState(ClassDeclaration state, ClassElement element) {
  final superclass = element.supertype?.element;
  if (element.isAbstract ||
      superclass == null ||
      !isFlutterClass(superclass, 'State') ||
      element.mixins.isNotEmpty) {
    return false;
  }
  for (final member in state.body.members) {
    switch (member) {
      case FieldDeclaration(isStatic: false):
        return false;
      case MethodDeclaration(:final name)
          when _lifecycleMethods.contains(name.lexeme):
        return false;
      default:
    }
  }
  final uses = _StateUseFinder();
  state.accept(uses);
  return !uses.found;
}

/// Finds a call of `setState` or a read of `mounted` of Flutter's `State`.
final class _StateUseFinder extends RecursiveAstVisitor<void> {
  bool found = false;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final element = node.element;
    if (isFlutterMember(element, of: 'State', named: 'setState') ||
        isFlutterMember(element, of: 'State', named: 'mounted')) {
      found = true;
    }
  }
}

/// The type names of a file, each with the class it names, and the text of
/// the other parts of its library.
final class _TypeNames extends RecursiveAstVisitor<void> {
  _TypeNames(this._unit);

  final ResolvedUnit _unit;
  final List<NamedType> _names = [];

  /// Whether [element] is named as a type anywhere in the file outside
  /// [places], or its name is written anywhere in another part of the
  /// library, where only the text is looked at.
  bool namesOutside(Element element, List<AstNode> places) =>
      _names.any(
        (name) =>
            name.element == element &&
            !places.any(
              (place) => place.offset <= name.offset && name.end <= place.end,
            ),
      ) ||
      _isWrittenInOtherParts(element.name ?? '');

  bool _isWrittenInOtherParts(String name) {
    final word = RegExp(
      r'(?<![\w$])'
      '${RegExp.escape(name)}'
      r'(?![\w$])',
    );
    return _unit.libraryElement.fragments.any(
      (fragment) =>
          fragment != _unit.unit.declaredFragment &&
          (!fragment.source.exists() ||
              word.hasMatch(fragment.source.contents.data)),
    );
  }

  @override
  void visitNamedType(NamedType node) {
    _names.add(node);
    super.visitNamedType(node);
  }
}
