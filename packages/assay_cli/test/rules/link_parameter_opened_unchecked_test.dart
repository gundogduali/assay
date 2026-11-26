import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = LinkParameterOpenedUnchecked();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of a text not reported before it, or a text and the
  /// text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<Object> texts, {
    Placed placed = const Placed(),
  }) async {
    final seen = <String, int>{};
    ViolationRange placeOf(Object text) => switch (text) {
      (final String text, final String inside) => rangeOfText(
        source,
        text,
        inside: inside,
      ),
      final String text => rangeOfText(
        source,
        text,
        occurrence: seen.update(text, (n) => n + 1, ifAbsent: () => 0),
      ),
      _ => throw ArgumentError.value(text, 'text'),
    };
    expect(await violationsOf(rule, source, placed: placed), [
      for (final text in texts) isViolationOf(rule.name, placeOf(text)),
    ]);
  }

  group('link_parameter_opened_unchecked declares', () {
    test('that it is an advisory rule of Flutter whose lowest preset is '
        'recommended, without a fix and a rule parameter of its own, of the '
        'security class of a link opened unchecked', () {
      expect(rule.name, 'link_parameter_opened_unchecked');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
      expect(
        rule.security,
        const SecurityClass([601, 939], MobileRisk.m4, 6.1),
      );
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('link_parameter_opened_unchecked reports', () {
    test('a value of the query of a route loaded in a web view, at the '
        'address', () async {
      const source = '''
import 'package:go_router/go_router.dart';
import 'package:webview_flutter/webview_flutter.dart';

final router = GoRouter(
  routes: [
    GoRoute(
      path: '/web',
      builder: (context, state) {
        final controller = WebViewController()
          ..loadRequest(Uri.parse(state.uri.queryParameters['url']!));
        return WebViewWidget(controller: controller);
      },
    ),
  ],
);
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, "Uri.parse(state.uri.queryParameters['url']!)"),
        ),
      ]);
      expect(
        violations.single.message,
        'This link comes from outside the app and is opened without a check '
        'of where it leads.',
      );
    });

    test('a parameter and the address of a route given to the launchers of '
        'url_launcher, through a local', () async {
      await expectReported(
        r'''
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:url_launcher/url_launcher_string.dart';

Future<void> follow(BuildContext context, GoRouterState state) async {
  await launchUrlString(state.pathParameters['target']!);
  final next = state.uri.queryParameters['next']!;
  await launchUrl(Uri.parse(next));
  await launchUrl(GoRouterState.of(context).uri);
  await launch('${state.uri}');
}
''',
        [
          "state.pathParameters['target']!",
          'Uri.parse(next)',
          'GoRouterState.of(context).uri',
          r"'${state.uri}'",
        ],
      );
    });

    test('a link of app_links: given to a listener of its streams, and '
        'awaited, under no check but of null and of whether an app can open '
        'it', () async {
      await expectReported(
        '''
import 'package:app_links/app_links.dart';
import 'package:url_launcher/url_launcher.dart';

void listen(AppLinks links) {
  links.uriLinkStream.listen((uri) => launchUrl(uri));
  AppLinks().stringLinkStream.listen((link) {
    launchUrl(Uri.parse(link));
  });
}

Future<void> openInitial(AppLinks links) async {
  final link = await links.getInitialLink();
  if (link != null) await launchUrl(link);
  final text = await links.getLatestLinkString();
  if (text is String && await canLaunchUrl(Uri.parse(text))) {
    await launchUrl(Uri.parse(text));
  }
}
''',
        [
          ('uri', 'launchUrl(uri)'),
          'Uri.parse(link)',
          ('link', 'launchUrl(link)'),
          ('Uri.parse(text)', 'launchUrl(Uri.parse(text))'),
        ],
      );
    });
  });

  group('link_parameter_opened_unchecked is silent', () {
    test('under a condition that names the link, and after an if that names '
        'it and leaves', () async {
      await expectReported('''
import 'package:app_links/app_links.dart';
import 'package:url_launcher/url_launcher.dart';

bool isAllowed(Uri uri) => uri.host == 'shop.dev';

void listen(AppLinks links) {
  links.uriLinkStream.listen((uri) {
    if (isAllowed(uri)) launchUrl(uri);
  });
  links.uriLinkStream.listen(
    (uri) => uri.host == 'shop.dev' && uri.scheme == 'https'
        ? launchUrl(uri)
        : null,
  );
  links.uriLinkStream.listen((uri) {
    switch (uri.host) {
      case 'shop.dev':
        launchUrl(uri);
    }
  });
  links.stringLinkStream.listen((link) {
    final uri = Uri.parse(link);
    if (!isAllowed(uri)) return;
    launchUrl(uri);
  });
  links.uriLinkStream.listen(
    (uri) async => isAllowed(uri) && await launchUrl(uri),
  );
}
''', []);
    });

    test('where the address writes its scheme and its host, and where the '
        'link only picks among fixed addresses', () async {
      await expectReported(r'''
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

const _shop = 'https://shop.dev';
final _help = Uri.parse('https://shop.dev/help');
final _pages = {'help': _help};

Future<void> follow(GoRouterState state) async {
  final id = state.pathParameters['id']!;
  await launchUrl(Uri.parse('https://shop.dev/items/$id'));
  await launchUrl(Uri.parse('$_shop${state.uri.path}'));
  await launchUrl(Uri.https('shop.dev', '/items/$id'));
  await launchUrl(state.extra == 'help' ? _help : Uri.parse('https://shop.dev'));
  await launchUrl(_pages[state.pathParameters['page']]!);
}
''', []);
    });

    test('for the extra object of a route, which the app hands to it itself '
        'and a link from outside never carries', () async {
      await expectReported('''
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> openExtra(GoRouterState state) async {
  await launchUrl(Uri.parse(state.extra! as String));
  final next = state.extra as String;
  await launchUrl(Uri.parse(next));
}
''', []);
    });

    test('for a link handed to project code first, a listener torn off, and '
        'a web view that loads no link', () async {
      await expectReported('''
import 'package:app_links/app_links.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

Uri checked(Uri uri) => uri;

Future<void> _open(Uri uri) async {
  await launchUrl(uri);
}

void listen(AppLinks links, GoRouterState state) {
  links.uriLinkStream.listen(_open);
  launchUrl(checked(state.uri));
  launchUrl(Uri.parse('https://shop.dev'));
}
''', []);
    });

    test('in debug-only code', () async {
      await expectReported('''
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

void follow(GoRouterState state) {
  if (kDebugMode) launchUrl(state.uri);
}
''', []);
    });

    test('on the test side', () async {
      await expectReported(
        '''
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

void follow(GoRouterState state) => launchUrl(state.uri);
''',
        [],
        placed: const Placed(path: 'test/follow_test.dart'),
      );
    });
  });
}
