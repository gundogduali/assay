/// A stand-in for the go_router library: declarations only.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';

typedef GoRouterWidgetBuilder =
    Widget Function(BuildContext context, GoRouterState state);

typedef GoRouterRedirect =
    FutureOr<String?> Function(BuildContext context, GoRouterState state);

abstract class RouteBase {
  const RouteBase({this.routes = const <RouteBase>[]});

  final List<RouteBase> routes;
}

class GoRoute extends RouteBase {
  const GoRoute({
    required this.path,
    this.name,
    this.builder,
    this.redirect,
    super.routes,
  });

  final String path;

  final String? name;

  final GoRouterWidgetBuilder? builder;

  final GoRouterRedirect? redirect;
}

class GoRouter extends ChangeNotifier {
  external GoRouter({
    required List<RouteBase> routes,
    String? initialLocation,
    Object? initialExtra,
    GoRouterRedirect? redirect,
  });

  external static GoRouter of(BuildContext context);

  external void go(String location, {Object? extra});

  external Future<T?> push<T extends Object?>(String location, {Object? extra});

  external void pop<T extends Object?>([T? result]);
}

class GoRouterState {
  const GoRouterState({
    required this.uri,
    required this.matchedLocation,
    this.name,
    this.path,
    this.fullPath,
    required this.pathParameters,
    this.extra,
    this.error,
  });

  external static GoRouterState of(BuildContext context);

  final Uri uri;

  final String matchedLocation;

  final String? name;

  final String? path;

  final String? fullPath;

  final Map<String, String> pathParameters;

  final Object? extra;

  final Exception? error;
}

extension GoRouterHelper on BuildContext {
  external void go(String location, {Object? extra});

  external Future<T?> push<T extends Object?>(String location, {Object? extra});

  external void goNamed(
    String name, {
    Map<String, String> pathParameters = const <String, String>{},
    Map<String, dynamic> queryParameters = const <String, dynamic>{},
    Object? extra,
  });
}
