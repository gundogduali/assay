import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/value_text.dart';

/// Reports a method or a function named without a call where its text is
/// shown: `'Total: $total'` or `print(user.describe)` where `total` and
/// `describe` are methods. The text is "Closure: () => int from Function
/// 'total'", never what the call would give.
///
/// Two places are looked at: an interpolation, and an argument of a call
/// that writes its arguments to a log, which is `print`, `debugPrint`, a
/// function or a method named `log`, a method of a logger, a value whose
/// class is named `Logger` or ends so, and a function or a method that
/// [loggingCalls] names. A tear-off given anywhere else, such as to
/// `expect`, to `identical` or as a value of a map, is passed on on
/// purpose and is not reported, and neither is a variable or a field that
/// holds a function, nor a getter.
///
/// A violation covers the tear-off. Its fix calls it, and is offered where
/// the method or the function takes no required argument.
final class TearOffInString extends Rule {
  /// Creates the rule.
  const TearOffInString();

  /// The rule parameter that names further functions and methods that
  /// write their arguments to a log.
  static const StringListRuleParameter loggingCalls = loggingCallsParameter;

  @override
  String get name => 'tear_off_in_string';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This names a method or a function without calling it, so the text '
      'shows a closure and not what the call gives.';

  @override
  String get howToFix => "Call it, with '()' and its arguments.";

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([loggingCalls]);

  @override
  RuleFix get fix => const RuleFix(
    description: 'Call the method or the function',
    write: _call,
    isAvailableAt: _isCallable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final further = parameters.valueOf(loggingCalls).toSet();
    final found = <Expression>[];
    unit.unit.accept(_ShownTearOffs(found, further));
    return [for (final tearOff in found) violationAt(unit, tearOff)];
  }
}

/// Collects each tear-off that is interpolated or written to a log.
final class _ShownTearOffs extends RecursiveAstVisitor<void> {
  _ShownTearOffs(this._found, this._further);

  final List<Expression> _found;
  final Set<String> _further;

  @override
  void visitInterpolationExpression(InterpolationExpression node) {
    if (_tornOff(node.expression) != null) _found.add(node.expression);
    super.visitInterpolationExpression(node);
  }

  @override
  void visitArgumentList(ArgumentList node) {
    if (!isLoggingCall(node.parent, _further)) {
      return super.visitArgumentList(node);
    }
    for (final argument in node.arguments) {
      final value = argument.argumentExpression;
      if (_tornOff(value) != null) {
        _found.add(value);
      }
    }
    super.visitArgumentList(node);
  }
}

/// The method or the function that [expression] tears off, or `null` where
/// it is no tear-off of one.
ExecutableElement? _tornOff(Expression expression) {
  if (expression is FunctionReference) return _tornOff(expression.function);
  final named = switch (expression) {
    SimpleIdentifier() => expression,
    PrefixedIdentifier(:final identifier) => identifier,
    PropertyAccess(:final propertyName) => propertyName,
    _ => null,
  };
  return switch (named?.element?.baseElement) {
    final ExecutableElement executable
        when executable is MethodElement ||
            executable is TopLevelFunctionElement ||
            executable is LocalFunctionElement =>
      executable,
    _ => null,
  };
}

/// The tear-off that the violation at [site] covers, where what it tears
/// off takes no required argument.
Expression? _callableAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final tearOff = node?.thisOrAncestorMatching(
    (one) =>
        one is Expression &&
        one.offset == site.offset &&
        one.length == site.length &&
        _tornOff(one) != null,
  );
  if (tearOff is! Expression) return null;
  final element = _tornOff(tearOff);
  final needsArguments =
      element?.formalParameters.any(
        (parameter) =>
            parameter.isRequiredPositional || parameter.isRequiredNamed,
      ) ??
      true;
  return needsArguments ? null : tearOff;
}

bool _isCallable(FixSite site) => _callableAt(site) != null;

void _call(FixSite site, DartFileEditBuilder builder) {
  final tearOff = _callableAt(site);
  if (tearOff == null) return;
  final interpolation = tearOff.parent;
  if (interpolation is InterpolationExpression &&
      interpolation.rightBracket == null) {
    final text = site.unit.content.substring(tearOff.offset, tearOff.end);
    builder.addSimpleReplacement(
      SourceRange(interpolation.offset, interpolation.length),
      '\${$text()}',
    );
    return;
  }
  builder.addSimpleInsertion(tearOff.end, '()');
}
