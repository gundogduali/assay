import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// The classes of Flutter whose first positional argument is the text they
/// show.
const _showingTheirFirstArgument = ['Text', 'SelectableText'];

/// The class of Flutter whose argument `text` is the text it shows.
const _span = 'TextSpan';

/// The members of `String` that give the text they are called on with its
/// letters changed or its ends trimmed, and any cut in it kept.
const _keepingTheCut = {
  'toUpperCase',
  'toLowerCase',
  'trim',
  'trimLeft',
  'trimRight',
};

/// Reports a `substring` of a `String`, or an index read `text[i]`, whose
/// value goes straight into text shown on screen: `Text(name[0])`,
/// `Text('${title.substring(0, 20)}...')`. Both count UTF-16 code units,
/// so they can cut an emoji, or a letter written with a combining mark, in
/// two.
///
/// The text shown is the first positional argument of a `Text` or a
/// `SelectableText` of Flutter, or the argument `text` of a `TextSpan`. The
/// cut is that argument itself, a value of a string interpolation that is
/// the argument, or an operand of a `+` of strings that is, also through
/// brackets and through `toUpperCase`, `toLowerCase` and the trims, which
/// keep the cut: `Text(name[0].toUpperCase())`.
///
/// A violation covers the call of `substring` or the index read.
final class SubstringOfDisplayText extends Rule {
  /// Creates the rule.
  const SubstringOfDisplayText();

  @override
  String get name => 'substring_of_display_text';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This cuts text shown on screen by UTF-16 code units, which can split '
      'an emoji or a letter with a combining mark in two.';

  @override
  String get howToFix =>
      "Cut the text by characters, such as 'text.characters.take(20)' or "
      "'name.characters.first'; Flutter's widgets library exports "
      'package:characters.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final cuts = <Expression>[];
    unit.unit.accept(_CutsOfShownText(cuts));
    return [
      for (final cut in cuts)
        if (cut is IndexExpression)
          saying(
            violationAt(unit, cut),
            message:
                'This index reads one UTF-16 code unit of text shown on '
                'screen, which can be half an emoji or a letter without its '
                'combining mark.',
            howToFix:
                'Read the text by characters, such as '
                "'name.characters.first'; Flutter's widgets library exports "
                'package:characters.',
          )
        else
          violationAt(unit, cut),
    ];
  }
}

/// Collects each `substring` and each index read of a string that goes
/// straight into the text a `Text`, a `SelectableText` or a `TextSpan`
/// shows.
final class _CutsOfShownText extends RecursiveAstVisitor<void> {
  _CutsOfShownText(this._cuts);

  final List<Expression> _cuts;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final shown = _shownTextOf(node);
    if (shown != null) _addCutsIn(shown);
    super.visitInstanceCreationExpression(node);
  }

  /// Adds each cut of [text] that goes straight into it: [text] itself, a
  /// value it interpolates, also in one of adjacent strings, or an operand
  /// of its `+`.
  void _addCutsIn(Expression text) {
    final value = _seenThrough(text);
    switch (value) {
      case StringInterpolation(:final elements):
        for (final element in elements.whereType<InterpolationExpression>()) {
          _addCutsIn(element.expression);
        }
      case AdjacentStrings(:final strings):
        strings.forEach(_addCutsIn);
      case BinaryExpression(:final leftOperand, :final rightOperand)
          when value.operator.type == TokenType.PLUS &&
              _isString(value.staticType):
        _addCutsIn(leftOperand);
        _addCutsIn(rightOperand);
      case _ when _isCut(value):
        _cuts.add(value);
    }
  }

  /// The text that [creation] shows, where it creates a `Text`, a
  /// `SelectableText` or a `TextSpan` of Flutter.
  static Expression? _shownTextOf(InstanceCreationExpression creation) {
    final type = creation.staticType;
    if (type is! InterfaceType) return null;
    final arguments = creation.argumentList.arguments;
    if (_showingTheirFirstArgument.any(
      (name) => isFlutterClass(type.element, name),
    )) {
      return arguments.whereType<Expression>().firstOrNull;
    }
    if (!isFlutterClass(type.element, _span)) return null;
    for (final argument in arguments) {
      if (argument is NamedArgument && argument.name.lexeme == 'text') {
        return argument.argumentExpression;
      }
    }
    return null;
  }

  /// What [value] passes on with any cut in it kept: what stands in its
  /// brackets, or what its `toUpperCase`, `toLowerCase` or trim is called
  /// on, as far as these go.
  static Expression _seenThrough(Expression value) {
    var current = value.unParenthesized;
    while (current is MethodInvocation &&
        _keepingTheCut.contains(current.methodName.name) &&
        _isStringMember(current.methodName.element)) {
      final target = current.realTarget;
      if (target == null) break;
      current = target.unParenthesized;
    }
    return current;
  }

  /// Whether [value] is a `substring` of a string or an index read of one.
  static bool _isCut(Expression value) => switch (value) {
    MethodInvocation(:final methodName) =>
      methodName.name == 'substring' && _isStringMember(methodName.element),
    IndexExpression() => _isString(value.realTarget.staticType),
    _ => false,
  };

  static bool _isStringMember(Element? element) {
    final owner = element?.enclosingElement;
    return element is MethodElement &&
        owner is InterfaceElement &&
        owner.library.isDartCore &&
        owner.name == 'String';
  }

  static bool _isString(DartType? type) =>
      type != null && type.isDartCoreString;
}
