import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/widget_arguments.dart';
import 'package:assay/src/rules/widget_expressions.dart';

/// Reports each text field of Flutter that is given no way to read what is
/// typed into it: what the user types is lost.
///
/// A text field is a widget of Flutter's own `TextField`, `TextFormField`,
/// `CupertinoTextField` or `CupertinoTextFormFieldRow`, not of a class
/// that extends one, which may read the text itself. A way to read the
/// text is an argument, other than the literal `null`, of these names:
///
/// - `controller`, which holds the text;
/// - `onChanged`, `onSubmitted`, `onFieldSubmitted` and `onSaved`, which
///   are given it;
/// - `validator`, which reads it;
/// - `onTap`, as for a field that opens a picker and shows its choice;
/// - a `key` that is a `GlobalKey`, through whose state the form field is
///   read;
///
/// and a field that takes no text: `readOnly` other than the literal
/// `false`, and `enabled` other than the literal `true`. The rule parameter
/// [valueArguments] names further arguments that count.
///
/// Each violation covers the name of the constructor.
final class TextFieldWithoutValueChannel extends Rule {
  /// Creates the rule.
  const TextFieldWithoutValueChannel();

  /// The rule parameter that names further arguments by which a text field
  /// is read.
  static const valueArguments = StringListRuleParameter(
    name: 'value_arguments',
    defaultValue: [],
    description:
        'The names of further arguments of a text field by which what is '
        'typed into it is read.',
  );

  @override
  String get name => 'text_field_without_value_channel';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      'Nothing reads what is typed into this text field: it has no '
      'controller and no callback that is given the text, so the input is '
      'lost.';

  @override
  String get howToFix =>
      "Give it a 'controller', or an 'onChanged' or 'onSubmitted' that keeps "
      'the text.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([valueArguments]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final unread = <ConstructorName>[];
    final further = parameters.valueOf(valueArguments).toSet();
    unit.unit.accept(_TextFieldVisitor(unread, further));
    return [for (final name in unread) violationAt(unit, name)];
  }
}

/// The text fields of Flutter.
const _textFields = [
  'TextField',
  'TextFormField',
  'CupertinoTextField',
  'CupertinoTextFormFieldRow',
];

/// The arguments by which what is typed into a text field is read.
const _readingArguments = {
  'controller',
  'onChanged',
  'onSubmitted',
  'onFieldSubmitted',
  'onSaved',
  'validator',
  'onTap',
};

/// Collects, in source order, the constructor names of the text fields that
/// nothing reads.
final class _TextFieldVisitor extends RecursiveAstVisitor<void> {
  _TextFieldVisitor(this._unread, this._further);

  final List<ConstructorName> _unread;
  final Set<String> _further;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final widget = widgetClassCreatedBy(node);
    if (widget != null &&
        _textFields.any((name) => isFlutterClass(widget, name)) &&
        !_isRead(node.argumentList)) {
      _unread.add(node.constructorName);
    }
    super.visitInstanceCreationExpression(node);
  }

  bool _isRead(ArgumentList arguments) {
    final given = givenArgumentNames(arguments);
    if (given.any((name) => _readingArguments.contains(name))) return true;
    if (given.any(_further.contains)) return true;
    return _givesOtherThan(
          namedArgumentOf(arguments, 'readOnly'),
          isNot: false,
        ) ||
        _givesOtherThan(namedArgumentOf(arguments, 'enabled'), isNot: true) ||
        _isGlobalKey(namedArgumentOf(arguments, 'key'));
  }

  /// Whether [argument] is given, with a value other than the literal
  /// [isNot].
  static bool _givesOtherThan(NamedArgument? argument, {required bool isNot}) {
    if (argument == null) return false;
    final value = argument.argumentExpression.unParenthesized;
    return !(value is BooleanLiteral && value.value == isNot);
  }

  static bool _isGlobalKey(NamedArgument? key) {
    final type = key?.argumentExpression.staticType;
    return type is InterfaceType &&
        isOrExtendsFlutterClass(type.element, 'GlobalKey');
  }
}
