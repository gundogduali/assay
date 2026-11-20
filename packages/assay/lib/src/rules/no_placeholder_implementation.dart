import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each function body that was never written: a placeholder stands
/// where the implementation is due.
///
/// A body is a placeholder in two cases. It does nothing but throw the
/// `UnimplementedError` of the SDK: it is `=> throw UnimplementedError(…)`,
/// or a block whose only statement is that throw. Or it is a block that
/// holds no statement and at least one marker comment: a comment in which
/// one of the [markers] stands as a whole word.
///
/// A body that has other code beside the throw or beside the marker comment
/// is not reported, and neither is a body that is empty or holds only
/// comments without a marker.
///
/// Each violation covers the placeholder itself: the throw expression, or
/// the first marker comment of the body.
final class NoPlaceholderImplementation extends Rule {
  /// Creates the rule.
  const NoPlaceholderImplementation();

  /// The rule parameter that lists the words which make a comment a marker
  /// comment.
  static const markers = StringListRuleParameter(
    name: 'markers',
    defaultValue: ['TODO', 'FIXME'],
    description:
        'The words that mark a comment as a note of work still to do. A '
        'marker is matched as a whole word, in the case it is written in.',
  );

  @override
  String get name => 'no_placeholder_implementation';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This body is a placeholder, not an implementation: it only throws '
      "'UnimplementedError' or holds only a marker comment.";

  @override
  String get howToFix =>
      'Write the body now; if the operation is unsupported on purpose throw '
      "'UnsupportedError', and if the body must stay empty say why in a "
      'comment without a marker.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([markers]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final placeholders = <SyntacticEntity>[];
    unit.unit.accept(
      _PlaceholderCollector(
        placeholders,
        _MarkerComments(parameters.valueOf(markers)),
      ),
    );
    return [
      for (final placeholder in placeholders) violationAt(unit, placeholder),
    ];
  }
}

/// Collects the placeholder of every function body that is one: its throw
/// expression or its first marker comment.
final class _PlaceholderCollector extends RecursiveAstVisitor<void> {
  _PlaceholderCollector(this._placeholders, this._markerComments);

  final List<SyntacticEntity> _placeholders;
  final _MarkerComments _markerComments;

  @override
  void visitExpressionFunctionBody(ExpressionFunctionBody node) {
    if (_unimplementedThrowIn(node.expression) case final thrown?) {
      _placeholders.add(thrown);
    }
    super.visitExpressionFunctionBody(node);
  }

  @override
  void visitBlockFunctionBody(BlockFunctionBody node) {
    final block = node.block;
    switch (block.statements) {
      case []:
        if (_markerComments.firstBefore(block.rightBracket)
            case final marker?) {
          _placeholders.add(marker);
        }
      case [ExpressionStatement(:final expression)]:
        if (_unimplementedThrowIn(expression) case final thrown?) {
          _placeholders.add(thrown);
        }
    }
    super.visitBlockFunctionBody(node);
  }

  /// [expression] when it is a throw of the SDK's `UnimplementedError`, and
  /// `null` when it is anything else.
  static ThrowExpression? _unimplementedThrowIn(Expression expression) {
    final thrown = expression.unParenthesized;
    if (thrown is! ThrowExpression) return null;
    final type = thrown.expression.staticType;
    return type is InterfaceType &&
            type.element.name == _unimplementedError &&
            type.element.library.isDartCore
        ? thrown
        : null;
  }

  static const _unimplementedError = 'UnimplementedError';
}

/// Tells a marker comment from any other comment.
final class _MarkerComments {
  /// Creates the test for the comments that hold one of [markers]. A marker
  /// that is empty is left out.
  _MarkerComments(List<String> markers) : _marker = _patternOf(markers);

  /// Matches a marker that stands as a whole word, or `null` when there is
  /// no marker to look for.
  final RegExp? _marker;

  /// The first marker comment among the comments directly before [token], or
  /// `null` when none of them is one.
  ///
  /// The comments of a block that holds no statement all stand before its
  /// closing bracket.
  Token? firstBefore(Token token) {
    final marker = _marker;
    if (marker == null) return null;
    for (
      Token? comment = token.precedingComments;
      comment != null;
      comment = comment.next
    ) {
      if (marker.hasMatch(comment.lexeme)) return comment;
    }
    return null;
  }

  static RegExp? _patternOf(List<String> markers) {
    final words = [
      for (final marker in markers)
        if (marker.trim().isNotEmpty) RegExp.escape(marker.trim()),
    ];
    if (words.isEmpty) return null;
    return RegExp('(?<![A-Za-z0-9_])(?:${words.join('|')})(?![A-Za-z0-9_])');
  }
}
