import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports a call that names the `call` method of a function:
/// `onDone.call(result)` where `onDone` has a function type.
/// `onDone(result)` says the same.
///
/// Where nothing shorter exists, `call` is not reported: after `?.`, as in
/// `onDone?.call(result)`, and in a cascade. Nor is it on a value whose
/// type is `Function` or `dynamic`, whose call checks its arguments only
/// when it runs, nor a `call` of an extension.
///
/// An object whose class declares a `call` method is not judged: there
/// `call` is the name of what the object does, as `loginUseCase.call(…)`
/// or a code builder's `refer('print').call([…])` show, and writing it
/// out says that an object, not a function, is called.
///
/// A violation covers the name `call`. Its fix deletes `.call`, where no
/// comment stands before the dot or the name.
final class CallMethodWrittenOut extends Rule {
  /// Creates the rule.
  const CallMethodWrittenOut();

  @override
  String get name => 'call_method_written_out';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This function can be called directly, so naming its call method '
      'adds nothing.';

  @override
  String get howToFix => 'Delete `.call` and call the function itself.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Call the function directly',
    write: _deleteCall,
    isAvailableAt: _isWrittenOutCall,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <SimpleIdentifier>[];
    unit.unit.accept(_WrittenOutCalls(names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the name of each `call` that a direct call can replace.
final class _WrittenOutCalls extends RecursiveAstVisitor<void> {
  _WrittenOutCalls(this._names);

  final List<SimpleIdentifier> _names;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_isNeedless(node)) _names.add(node.methodName);
    super.visitMethodInvocation(node);
  }
}

/// Whether [node] names the `call` of a value that can be called without
/// the name.
bool _isNeedless(MethodInvocation node) {
  final target = node.target;
  if (node.methodName.name != 'call' ||
      node.isCascaded ||
      node.operator?.lexeme != '.' ||
      target == null ||
      target is ThisExpression ||
      target is SuperExpression) {
    return false;
  }
  final element = node.methodName.element;
  return target.staticType is FunctionType &&
      element is! ExtensionElement &&
      element?.enclosingElement is! ExtensionElement;
}

/// The invocation of the violation at [site], or `null` where there is
/// none to fix.
MethodInvocation? _invocationAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final invocation = node?.parent;
  return node is SimpleIdentifier &&
          node.offset == site.offset &&
          invocation is MethodInvocation &&
          invocation.methodName == node &&
          invocation.operator?.precedingComments == null &&
          node.token.precedingComments == null &&
          _isNeedless(invocation)
      ? invocation
      : null;
}

bool _isWrittenOutCall(FixSite site) => _invocationAt(site) != null;

void _deleteCall(FixSite site, DartFileEditBuilder builder) {
  final invocation = _invocationAt(site);
  final target = invocation?.target;
  if (invocation == null || target == null) return;
  builder.addDeletion(
    SourceRange(target.end, invocation.methodName.end - target.end),
  );
}
