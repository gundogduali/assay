import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/security_class.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/debug_only.dart';
import 'package:assay/src/rules/local_hosts.dart';
import 'package:assay/src/rules/network_sinks.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/url_values.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// Reports a URL of the scheme `http`, or `ws` for a web socket, whose host
/// the code writes and which is no local host, given to a call that sends a
/// request or loads a page: whoever is on the network between the app and
/// the host can read the request and its answer, and change them.
///
/// The calls are those that [sentToBy] names: of package:http, of the
/// `HttpClient` and the `WebSocket` of `dart:io` (the methods of
/// `HttpClient` that take a host speak plain HTTP always, so their host is
/// judged), of dio, the `loadRequest` of webview_flutter, Flutter's
/// `Image.network` and `NetworkImage`, and url_launcher where it opens the
/// page in a web view of the app. The URL is read as [UrlValue.of] reads
/// it: a literal, a constant, a local variable that keeps its value, and
/// the `Uri` made of one of them.
///
/// Silent for a local host ([isLocalHost]: the device, the emulator's
/// computer, a private network, a name reserved for examples and tests) and
/// for a host that the rule parameter `allowed_hosts` names; for a host
/// that the code does not write whole (`'http://$host/'`); for a URL that
/// is built and not given to such a call in the function, such as a link
/// shown as text; in debug-only code; and on the test side.
///
/// A violation covers the URL.
final class CleartextRequest extends Rule {
  /// Creates the rule.
  const CleartextRequest();

  /// The rule parameter that names further hosts that may be reached over
  /// plain HTTP, beside the local hosts.
  static const allowedHosts = StringListRuleParameter(
    name: 'allowed_hosts',
    defaultValue: [],
    description:
        'Further hosts that a request may reach over plain HTTP, beside the '
        'local hosts, such as a device on your local network; *.lan names '
        'every host below lan.',
  );

  @override
  String get name => 'cleartext_request';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  SecurityClass get security => _security;

  /// The security class of the rule.
  static const _security = SecurityClass([319], MobileRisk.m5, 7.4);

  @override
  String get message =>
      'This request goes over plain HTTP, so anyone on the network can read '
      'and change it.';

  @override
  String get howToFix =>
      'Use https://; if the host is a device on your local network, add it '
      'to allowed_hosts.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([allowedHosts]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final allowed = [
      for (final host in parameters.valueOf(allowedHosts)) host.toLowerCase(),
    ];
    final found = <(Expression, UrlValue)>[];
    unit.unit.accept(_Requests(unit.unit, allowed, found));
    return [
      for (final (url, value) in found)
        saying(
          violationAt(unit, url),
          message: _messageFor(value),
          howToFix: _howToFixFor(value),
        ),
    ];
  }

  static String _messageFor(UrlValue url) => url.scheme == _webSocketScheme
      ? 'This connection goes to ${url.host} over a web socket without TLS, '
            'so anyone on the network can read and change it.'
      : 'This request goes to ${url.host} over plain HTTP, so anyone on the '
            'network can read and change it.';

  static String _howToFixFor(UrlValue url) =>
      'Use ${url.scheme == _webSocketScheme ? 'wss' : 'https'}://; if '
      '${url.host} is a device on your local network, add it to '
      'allowed_hosts.';
}

const _webSocketScheme = 'ws';

/// The schemes that send in clear text.
const Set<String> _clearSchemes = {'http', _webSocketScheme};

/// Collects each URL in clear text that a call sends a request to.
final class _Requests extends RecursiveAstVisitor<void> {
  _Requests(this._unit, this._allowed, this._found);

  final CompilationUnit _unit;
  final List<String> _allowed;
  final List<(Expression, UrlValue)> _found;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    _judge(node);
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _judge(node);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    _judge(node);
    super.visitAssignmentExpression(node);
  }

  void _judge(AstNode node) {
    final sent = sentToBy(node);
    if (sent == null || isInDebugOnlyCode(node)) return;
    final url = sent.isHostOnly
        ? switch (UrlValue.wholeTextOf(sent.url, _unit)) {
            final host? when host.isNotEmpty => UrlValue(
              scheme: 'http',
              host: host.toLowerCase(),
            ),
            _ => null,
          }
        : UrlValue.of(sent.url, _unit);
    if (url == null ||
        !_clearSchemes.contains(url.scheme) ||
        isLocalHost(url.host) ||
        _isAllowed(url.host)) {
      return;
    }
    _found.add((sent.url, url));
  }

  /// Whether the rule parameter `allowed_hosts` names [host], itself or by
  /// `*.` and a name above it.
  bool _isAllowed(String host) => _allowed.any(
    (allowed) => allowed.startsWith('*.')
        ? host.endsWith(allowed.substring(1))
        : host == allowed,
  );
}
