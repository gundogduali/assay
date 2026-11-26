/// What the rule of unchecked links takes for a link from outside the app:
/// what go_router and app_links hand the app of the link that opened it.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rules/package_members.dart';

const _routerState = KnownClass('go_router', 'GoRouterState');
const _appLinks = KnownClass('app_links', 'AppLinks');

/// The members of a state of go_router that hold what the link of a route
/// says. Its `extra` is none: the app hands it to the route itself, and a
/// link from outside never carries one.
const _ofState = {'uri', 'pathParameters'};

/// The streams of app_links of the links that open the app.
const _linkStreams = {'uriLinkStream', 'stringLinkStream'};

/// The methods of app_links that give the link that opened the app.
const _linkGetters = {
  'getInitialLink',
  'getInitialLinkString',
  'getLatestLink',
  'getLatestLinkString',
};

/// Whether [expression] is a link from outside the app, or a part of one:
/// the `uri` or the `pathParameters` of a `GoRouterState` of go_router;
/// the parameter of a function literal given to `listen` on the
/// `uriLinkStream` or the `stringLinkStream` of app_links; or the awaited
/// value of its `getInitialLink`, `getInitialLinkString`, `getLatestLink`
/// or `getLatestLinkString`.
bool isLinkFromOutside(Expression expression) => switch (expression) {
  PrefixedIdentifier(:final identifier) => _routerState.hasMember(
    identifier.element,
    _ofState,
  ),
  PropertyAccess(:final propertyName) => _routerState.hasMember(
    propertyName.element,
    _ofState,
  ),
  AwaitExpression(expression: MethodInvocation(:final methodName)) =>
    _appLinks.hasMember(methodName.element, _linkGetters),
  final SimpleIdentifier name => _isListenedLink(name),
  _ => false,
};

/// The parts of [expression] whose link it keeps: the map or the list it
/// reads a value of (`pathParameters['id']`) and the link whose query it
/// reads (`uri.queryParameters`).
Iterable<Expression> linkParts(Expression expression) => switch (expression) {
  IndexExpression(:final target?) => [target],
  PrefixedIdentifier(:final prefix, :final identifier)
      when _queries.contains(identifier.name) =>
    [prefix],
  PropertyAccess(:final target?, :final propertyName)
      when _queries.contains(propertyName.name) =>
    [target],
  _ => const [],
};

/// The members of a `Uri` that hold its query.
const _queries = {'queryParameters', 'queryParametersAll'};

/// Whether [name] reads the parameter of a function literal given to
/// `listen` on a stream of links of app_links.
bool _isListenedLink(SimpleIdentifier name) {
  final parameter = name.element?.baseElement;
  if (parameter is! FormalParameterElement) return false;
  for (var node = name.parent; node != null; node = node.parent) {
    if (node is FunctionExpression && _declares(node, parameter)) {
      return _listensToLinks(node);
    }
  }
  return false;
}

/// Whether [function] declares [parameter].
bool _declares(FunctionExpression function, Element parameter) =>
    function.parameters?.parameters.any(
      (declared) => declared.declaredFragment?.element.baseElement == parameter,
    ) ??
    false;

/// Whether [function] is what `listen` on a stream of links of app_links
/// is given for the links.
bool _listensToLinks(FunctionExpression function) => switch (function.parent) {
  ArgumentList(
    parent: MethodInvocation(
      :final methodName,
      :final realTarget?,
      :final argumentList,
    ),
  ) =>
    methodName.name == 'listen' &&
        positionalArgument(argumentList, 0) == function &&
        _isLinkStream(realTarget),
  _ => false,
};

/// Whether [stream] reads a stream of links of app_links.
bool _isLinkStream(Expression stream) => switch (stream) {
  PrefixedIdentifier(:final identifier) => _appLinks.hasMember(
    identifier.element,
    _linkStreams,
  ),
  PropertyAccess(:final propertyName) => _appLinks.hasMember(
    propertyName.element,
    _linkStreams,
  ),
  _ => false,
};
