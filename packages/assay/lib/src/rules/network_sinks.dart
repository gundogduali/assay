/// The calls that send a request or load a page, and where each takes the
/// URL from, for the rule that reports a request in clear text.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rules/package_members.dart';

/// What a call sends a request to: the argument that holds its URL, or
/// only its host where the call always speaks plain HTTP.
typedef SentTo = ({Expression url, bool isHostOnly});

/// Where [node] sends a request or loads a page, where it is a call that
/// does: `null` for any other node.
///
/// The calls are those of package:http (its functions at the top level,
/// the methods of its `Client` and the constructors of its requests), of
/// the `HttpClient` and the `WebSocket` of `dart:io`, of dio (the methods
/// of `Dio` and the base URL of its options), the `loadRequest` of a
/// controller of webview_flutter, Flutter's `Image.network` and
/// `NetworkImage`, and the `launchUrl` and `launchUrlString` of
/// url_launcher where they open the page in a web view of the app, by
/// `mode: LaunchMode.inAppWebView`; in any other mode the browser opens
/// it, under its own rules.
SentTo? sentToBy(AstNode node) => switch (node) {
  MethodInvocation() => _sentToByCall(node),
  InstanceCreationExpression() => _sentToByCreation(node),
  AssignmentExpression(:final writeElement, :final rightHandSide)
      when _isBaseUrlOfDio(writeElement) =>
    (url: rightHandSide, isHostOnly: false),
  _ => null,
};

const _httpFunctions = {
  'get',
  'post',
  'put',
  'patch',
  'delete',
  'head',
  'read',
  'readBytes',
};
const _httpClient = KnownClass('http', 'Client');
const _httpRequests = [
  KnownClass('http', 'Request'),
  KnownClass('http', 'StreamedRequest'),
  KnownClass('http', 'MultipartRequest'),
];

const _ioClient = KnownClass('dart:io', 'HttpClient');
const _ioUrlMethods = {
  'getUrl',
  'postUrl',
  'putUrl',
  'patchUrl',
  'deleteUrl',
  'headUrl',
};
const _ioHostMethods = {'get', 'post', 'put', 'patch', 'delete', 'head'};
const _webSocket = KnownClass('dart:io', 'WebSocket');

const _dio = KnownClass('dio', 'Dio');
const _dioPathMethods = {
  'get',
  'post',
  'put',
  'patch',
  'delete',
  'head',
  'request',
};
const _dioUriMethods = {
  'getUri',
  'postUri',
  'putUri',
  'patchUri',
  'deleteUri',
  'headUri',
  'requestUri',
};
const _dioOptions = KnownClass('dio', 'BaseOptions');
const _baseUrl = 'baseUrl';

const _webViewController = KnownClass('webview_flutter', 'WebViewController');
const _image = KnownClass('flutter', 'Image');
const _networkImage = KnownClass('flutter', 'NetworkImage');
const _launchFunctions = {'launchUrl', 'launchUrlString'};
const _launchMode = KnownClass('url_launcher', 'LaunchMode');

SentTo? _sentToByCall(MethodInvocation call) {
  final element = call.methodName.element;
  final arguments = call.argumentList;
  final url = _urlAtOfSdkOrHttp(element) ?? _urlAtOfPlugin(element, arguments);
  if (url != null) {
    final argument = positionalArgument(arguments, url);
    return argument == null ? null : (url: argument, isHostOnly: false);
  }
  final host = switch (element) {
    _ when _ioClient.hasMember(element, _ioHostMethods) => 0,
    _ when _ioClient.hasMember(element, const {'open'}) => 1,
    _ => null,
  };
  final argument = host == null ? null : positionalArgument(arguments, host);
  return argument == null ? null : (url: argument, isHostOnly: true);
}

/// The position of the URL among the positional arguments of a call of
/// [element], where it is a call of package:http, of the `HttpClient` of
/// `dart:io` by a URL, or of its `WebSocket`.
int? _urlAtOfSdkOrHttp(Element? element) => switch (element) {
  _ when isTopLevelFunctionOf(element, 'http', _httpFunctions) => 0,
  _ when _httpClient.hasMember(element, _httpFunctions) => 0,
  _ when _ioClient.hasMember(element, _ioUrlMethods) => 0,
  _ when _ioClient.hasMember(element, const {'openUrl'}) => 1,
  _ when _webSocket.hasMember(element, const {'connect'}) => 0,
  _ => null,
};

/// The position of the URL among the positional arguments of a call of
/// [element] with [arguments], where it is a call of dio, of a web view,
/// or of url_launcher that opens a web view of the app.
int? _urlAtOfPlugin(Element? element, ArgumentList arguments) =>
    switch (element) {
      _ when _dio.hasMember(element, _dioPathMethods) => 0,
      _ when _dio.hasMember(element, _dioUriMethods) => 0,
      _ when _webViewController.hasMember(element, const {'loadRequest'}) => 0,
      _
          when isTopLevelFunctionOf(
                element,
                'url_launcher',
                _launchFunctions,
              ) &&
              _opensInWebView(arguments) =>
        0,
      _ => null,
    };

SentTo? _sentToByCreation(InstanceCreationExpression creation) {
  final arguments = creation.argumentList;
  final url = switch (creation) {
    _ when _httpRequests.any((request) => request.isMadeBy(creation, _new)) =>
      positionalArgument(arguments, 1),
    _ when _dioOptions.isMadeBy(creation, _new) => namedArgument(
      arguments,
      _baseUrl,
    ),
    _ when _image.isMadeBy(creation, const {'network'}) => positionalArgument(
      arguments,
      0,
    ),
    _ when _networkImage.isMadeBy(creation, _new) => positionalArgument(
      arguments,
      0,
    ),
    _ => null,
  };
  return url == null ? null : (url: url, isHostOnly: false);
}

const _new = {'new'};

/// Whether [setter] is the setter of the base URL of the options of dio.
bool _isBaseUrlOfDio(Element? setter) =>
    setter is SetterElement &&
    setter.variable.name == _baseUrl &&
    isFromPackage(setter, 'dio');

/// Whether [arguments], of a call of url_launcher, open the page in a web
/// view of the app: `mode: LaunchMode.inAppWebView`.
bool _opensInWebView(ArgumentList arguments) {
  final mode = namedArgument(arguments, 'mode');
  final element = switch (mode) {
    Identifier(:final element) => element,
    PropertyAccess(:final propertyName) => propertyName.element,
    DotShorthandPropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  return element is GetterElement &&
      element.name == 'inAppWebView' &&
      _launchMode.isIt(element.enclosingElement);
}
