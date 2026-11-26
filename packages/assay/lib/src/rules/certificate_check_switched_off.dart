import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/security_class.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/debug_only.dart';
import 'package:assay/src/rules/literal_folding.dart';
import 'package:assay/src/rules/package_members.dart';
import 'package:assay/src/rules/test_side.dart';

/// Reports a callback that accepts every certificate that the check of TLS
/// refused, where it is given that decision: whoever intercepts the
/// connection can then read it and change it.
///
/// The places are the `badCertificateCallback` of an `HttpClient` of
/// `dart:io`, set by an assignment or in a cascade (inside an override of
/// `HttpOverrides.createHttpClient` and in the `createHttpClient` of dio's
/// `IOHttpClientAdapter` as well, which set it so); the `onBadCertificate`
/// of `connect`, `startConnect` and `secure` of `SecureSocket` and
/// `RawSecureSocket`; and the `onSslAuthError` of a `NavigationDelegate` of
/// webview_flutter, whose callback calls `proceed()` on the error it is
/// given as a statement of its own body.
///
/// A callback accepts every certificate when it is a function literal, or a
/// tear-off of a function that the same file declares, whose every return,
/// one at least, or whose expression body, folds to `true` from literals
/// alone. A callback that reads its certificate, its host or its port, as
/// one that pins a certificate or trusts a proxy on a known host does,
/// returns no literal and is not reported; nor is dio's
/// `validateCertificate`, which checks a certificate after the check of TLS
/// accepted it, a tear-off of a function of another file, whose body is not
/// seen, debug-only code, and the test side.
///
/// A violation covers the callback.
final class CertificateCheckSwitchedOff extends Rule {
  /// Creates the rule.
  const CertificateCheckSwitchedOff();

  @override
  String get name => 'certificate_check_switched_off';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  SecurityClass get security => _security;

  /// The security class of the rule.
  static const _security = SecurityClass([295], MobileRisk.m5, 8.1);

  @override
  String get message =>
      'This callback accepts every certificate, so anyone who intercepts '
      'the connection can read and change it.';

  @override
  String get howToFix =>
      'Remove the callback; to trust a proxy of your own, accept only its '
      'certificate and only in debug builds.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final found = <Expression>[];
    unit.unit.accept(_Callbacks(unit.unit, found));
    return [for (final callback in found) violationAt(unit, callback)];
  }
}

const _httpClient = KnownClass('dart:io', 'HttpClient');
const _secureSockets = [
  KnownClass('dart:io', 'SecureSocket'),
  KnownClass('dart:io', 'RawSecureSocket'),
];
const _connections = {'connect', 'startConnect', 'secure'};
const _navigationDelegate = KnownClass('webview_flutter', 'NavigationDelegate');
const _delegateConstructors = {
  'new',
  'fromPlatformCreationParams',
  'fromPlatform',
};
const _sslAuthError = KnownClass('webview_flutter', 'SslAuthError');

/// Collects each callback that accepts every certificate.
final class _Callbacks extends RecursiveAstVisitor<void> {
  _Callbacks(this._unit, this._found);

  final CompilationUnit _unit;
  final List<Expression> _found;

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    if (_httpClient.hasMember(node.writeElement, const {
      'badCertificateCallback',
    })) {
      _judge(node.rightHandSide, _acceptsEvery);
    }
    super.visitAssignmentExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final element = node.methodName.element;
    if (_secureSockets.any(
      (socket) => socket.hasMember(element, _connections),
    )) {
      _judge(
        namedArgument(node.argumentList, 'onBadCertificate'),
        _acceptsEvery,
      );
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (_navigationDelegate.isMadeBy(node, _delegateConstructors)) {
      _judge(namedArgument(node.argumentList, 'onSslAuthError'), _proceeds);
    }
    super.visitInstanceCreationExpression(node);
  }

  void _judge(Expression? callback, bool Function(FunctionBody) accepts) {
    if (callback == null || isInDebugOnlyCode(callback)) return;
    final body = _bodyOf(callback);
    if (body != null && accepts(body)) _found.add(callback);
  }

  /// The body of [callback]: of a function literal, or of a function that
  /// this file declares and [callback] tears off.
  FunctionBody? _bodyOf(Expression callback) {
    final plain = callback.unParenthesized;
    if (plain is FunctionExpression) return plain.body;
    final element = switch (plain) {
      SimpleIdentifier(:final element) => element,
      PrefixedIdentifier(:final element) => element,
      _ => null,
    };
    if (element is! ExecutableElement) return null;
    final found = _Declared(element.baseElement);
    _unit.accept(found);
    return found.body;
  }
}

/// Whether every return of [body], one at least, or its expression body
/// folds to `true` from literals.
bool _acceptsEvery(FunctionBody body) {
  if (body is ExpressionFunctionBody) return foldsToTrue(body.expression);
  final returns = <ReturnStatement>[];
  body.accept(_Returns(returns));
  return returns.isNotEmpty &&
      returns.every(
        (statement) =>
            statement.expression != null && foldsToTrue(statement.expression!),
      );
}

/// Whether [body], the body of an `onSslAuthError`, calls `proceed()` of
/// the error it is given as a statement of its own, or as its expression.
bool _proceeds(FunctionBody body) {
  final parameter = switch (body.parent) {
    FunctionExpression(:final parameters?) =>
      parameters.parameters.firstOrNull?.declaredFragment?.element,
    MethodDeclaration(:final parameters?) =>
      parameters.parameters.firstOrNull?.declaredFragment?.element,
    _ => null,
  };
  if (parameter == null) return false;
  final statements = switch (body) {
    ExpressionFunctionBody(:final expression) => [expression],
    BlockFunctionBody(:final block) => [
      for (final statement in block.statements)
        if (statement is ExpressionStatement) statement.expression,
    ],
    _ => const <Expression>[],
  };
  return statements.any((statement) => _isProceedOf(statement, parameter));
}

/// Whether [expression] calls `proceed()` of the error [parameter], awaited
/// or not.
bool _isProceedOf(Expression expression, Element parameter) {
  final plain = switch (expression.unParenthesized) {
    AwaitExpression(:final expression) => expression.unParenthesized,
    final other => other,
  };
  return plain is MethodInvocation &&
      _sslAuthError.hasMember(plain.methodName.element, const {'proceed'}) &&
      switch (plain.realTarget) {
        SimpleIdentifier(:final element) => element == parameter,
        _ => false,
      };
}

/// Collects the returns of a function body, but those of the functions
/// inside it.
final class _Returns extends RecursiveAstVisitor<void> {
  _Returns(this._returns);

  final List<ReturnStatement> _returns;

  @override
  void visitReturnStatement(ReturnStatement node) => _returns.add(node);

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}

/// Finds the body of the declaration of one function or method in a file.
final class _Declared extends RecursiveAstVisitor<void> {
  _Declared(this._function);

  final Element _function;

  FunctionBody? body;

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    if (node.declaredFragment?.element.baseElement == _function) {
      body = node.functionExpression.body;
      return;
    }
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (node.declaredFragment?.element.baseElement == _function) {
      body = node.body;
      return;
    }
    super.visitMethodDeclaration(node);
  }
}
