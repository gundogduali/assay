import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/precedence.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/sdk_diagnostic.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/side_effect_forms.dart';

/// The analyzer's own warning of a future returned unawaited from a `try`.
const _unawaitedReturnInTryBlock = SdkDiagnostic.warning(
  'unawaited_return_in_try_block',
  since: SdkRelease(3, 13),
);

/// Reports each future that an `async` function returns from inside the
/// body of a `try` without awaiting it: `try { return load(); } catch ...`.
///
/// The function's own future then completes with the returned one, after
/// the `try` is left: a failure of the returned future passes by the
/// `catch` clauses, which never see it, and the `finally` block runs
/// before the work it guards is done, releasing a lock or closing a file
/// too early.
///
/// A `return` in a `catch` clause or a `finally` block of the `try` is not
/// reported, since nothing after it waits for the future, and neither is a
/// `return` in a closure, which belongs to that closure, nor one in a
/// function that is not `async` or that is a generator. The returned
/// value is reported where its type is a `Future`, a subtype of it or a
/// `FutureOr`; a value of the type `dynamic` is not.
///
/// A violation covers the returned value. Its fix awaits it, in brackets
/// where `await` would bind tighter than the value's operators.
///
/// From Dart 3.13 on, the analyzer reports the same defect itself, with its
/// warning `unawaited_return_in_try_block` at the `return`, in every form
/// the rule reports in code that compiles, and the rule leaves each place
/// to it.
final class ReturnUnawaitedInTry extends Rule {
  /// Creates the rule.
  const ReturnUnawaitedInTry();

  @override
  String get name => 'return_unawaited_in_try';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This future is returned from a try without being awaited, so its '
      'failure escapes the catch clauses and the finally block runs before '
      'it completes.';

  @override
  String get howToFix => "Return 'await' of the future inside the try.";

  @override
  RuleFix get fix => const RuleFix(
    description: 'Await the returned future',
    write: _await,
    isAvailableAt: _isAwaitable,
  );

  @override
  SdkDiagnostic get reportedBySdk => _unawaitedReturnInTryBlock;

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final returned = <Expression>[];
    unit.unit.accept(_UnawaitedReturns(returned));
    return [for (final value in returned) violationAt(unit, value)];
  }
}

/// Collects each future returned without `await` from the body of a `try`
/// in an `async` function.
final class _UnawaitedReturns extends RecursiveAstVisitor<void> {
  _UnawaitedReturns(this._returned);

  final List<Expression> _returned;

  @override
  void visitReturnStatement(ReturnStatement node) {
    final value = node.expression;
    if (value != null &&
        value.unParenthesized is! AwaitExpression &&
        _isFuture(value.staticType) &&
        _isInTryOfAsyncBody(node)) {
      _returned.add(value);
    }
    super.visitReturnStatement(node);
  }
}

/// Whether [type] is a future: a `Future`, a subtype of it or a
/// `FutureOr`, nullable or not.
bool _isFuture(DartType? type) =>
    type != null && (type.isDartAsyncFutureOr || isOrImplementsFuture(type));

/// Whether [statement] is inside the body of a `try`, and the function body
/// it belongs to is `async` and no generator.
bool _isInTryOfAsyncBody(ReturnStatement statement) {
  var inTry = false;
  AstNode child = statement;
  for (var node = statement.parent; node != null; node = node.parent) {
    if (node is FunctionBody) {
      return inTry && node.isAsynchronous && !node.isGenerator;
    }
    if (node is TryStatement && identical(node.body, child)) inTry = true;
    child = node;
  }
  return false;
}

/// The returned value that the violation at [site] covers.
Expression? _valueAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final statement = node?.thisOrAncestorOfType<ReturnStatement>();
  final value = statement?.expression;
  return value != null &&
          value.offset == site.offset &&
          value.length == site.length
      ? value
      : null;
}

bool _isAwaitable(FixSite site) => _valueAt(site) != null;

void _await(FixSite site, DartFileEditBuilder builder) {
  final value = _valueAt(site);
  if (value == null) return;
  if (value.precedence < Precedence.prefix) {
    builder
      ..addSimpleInsertion(value.offset, 'await (')
      ..addSimpleInsertion(value.end, ')');
  } else {
    builder.addSimpleInsertion(value.offset, 'await ');
  }
}
