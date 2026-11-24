import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each value of an enum taken by its position from an index that
/// comes from elsewhere: `Status.values[json['status'] as int]`,
/// `Status.values[prefs.getInt('status')!]`, `Status.values.elementAt(i)`.
///
/// Such an index was written down earlier, in storage, in a message or by
/// a caller, as the `index` of a value. Inserting a value into the enum or
/// reordering it changes which value each stored number means, and nothing
/// fails: the code reads a wrong value from then on.
///
/// The rule leaves alone an index that is a position and not a stored
/// number:
///
/// - a literal, `Status.values[0]`;
/// - the variable of a `for` loop or of a `for` in a collection literal,
///   which walks the values;
/// - a parameter of a function literal, as the `index` that a builder of a
///   list or an `onTap` of tabs is given;
/// - an expression that reads a name that ends in `index`, as
///   `Mode.values[(mode.index + 1) % Mode.values.length]` cycles through
///   the values, `Tab.values[controller.index]` follows a controller of tabs
///   and `Page.values[_selectedIndex]` a selection.
///
/// A violation covers the reading of the value.
final class EnumValueByIndex extends Rule {
  /// Creates the rule.
  const EnumValueByIndex();

  @override
  String get name => 'enum_value_by_index';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This takes an enum value by its position, so reordering the enum or '
      'adding a value changes which value a stored index means.';

  @override
  String get howToFix =>
      "Store the value by its name and read it back with 'values.byName', or "
      'by a field of the enum of its own.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final readings = <AstNode>[];
    unit.unit.accept(_ReadingByIndexCollector(readings));
    return [for (final reading in readings) violationAt(unit, reading)];
  }
}

/// Collects each reading of an enum value by an index that comes from
/// elsewhere.
final class _ReadingByIndexCollector extends RecursiveAstVisitor<void> {
  _ReadingByIndexCollector(this._readings);

  final List<AstNode> _readings;

  @override
  void visitIndexExpression(IndexExpression node) {
    if (_isValuesOfEnum(node.realTarget) && _isStoredNumber(node.index)) {
      _readings.add(node);
    }
    super.visitIndexExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final arguments = node.argumentList.arguments;
    if (node.methodName.name == 'elementAt' &&
        arguments.length == 1 &&
        _isValuesOfEnum(node.realTarget) &&
        _isStoredNumber(arguments.single.argumentExpression)) {
      _readings.add(node);
    }
    super.visitMethodInvocation(node);
  }

  /// Whether [target] is the `values` of an enum.
  static bool _isValuesOfEnum(Expression? target) {
    final element = switch (target) {
      SimpleIdentifier(:final element) ||
      PrefixedIdentifier(:final element) => element,
      PropertyAccess(:final propertyName) => propertyName.element,
      _ => null,
    };
    return element is GetterElement &&
        element.isStatic &&
        element.name == 'values' &&
        element.enclosingElement is EnumElement;
  }

  /// Whether [index] may be a number that was stored, rather than a
  /// position the code walks or is given.
  static bool _isStoredNumber(Expression index) {
    final value = index.unParenthesized;
    if (value is IntegerLiteral || _readsAnIndex(value)) return false;
    final element = value is SimpleIdentifier ? value.element : null;
    return element == null || !_isPosition(element, index);
  }

  /// Whether [expression] reads a name that ends in `index`, as the
  /// `index` of a value or the `selectedIndex` of a state does.
  static bool _readsAnIndex(Expression expression) {
    final finder = _IndexReadFinder();
    expression.accept(finder);
    return finder.found;
  }

  /// Whether [element], read at [use], is the variable of a `for` loop or
  /// a `for` element around it or a parameter of a function literal around it.
  static bool _isPosition(Element element, AstNode use) {
    for (AstNode? place = use; place != null; place = place.parent) {
      final declared = switch (place) {
        ForStatement(:final forLoopParts) ||
        ForElement(:final forLoopParts) => _loopVariablesOf(forLoopParts),
        FunctionExpression(:final parameters?, :final parent)
            when parent is! FunctionDeclaration =>
          [
            for (final parameter in parameters.parameters)
              parameter.declaredFragment?.element,
          ],
        _ => const <Element?>[],
      };
      if (declared.contains(element)) return true;
    }
    return false;
  }

  static List<Element?> _loopVariablesOf(ForLoopParts parts) => switch (parts) {
    ForPartsWithDeclarations(:final variables) => [
      for (final variable in variables.variables)
        variable.declaredFragment?.element,
    ],
    ForEachPartsWithDeclaration(:final loopVariable) => [
      loopVariable.declaredFragment?.element,
    ],
    _ => const [],
  };
}

/// Finds a name that ends in `index`, whatever its case, in what it
/// visits.
final class _IndexReadFinder extends RecursiveAstVisitor<void> {
  bool found = false;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name.toLowerCase().endsWith('index')) found = true;
  }
}
