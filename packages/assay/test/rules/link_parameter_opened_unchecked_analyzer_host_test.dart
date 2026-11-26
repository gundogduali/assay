import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `link_parameter_opened_unchecked`: a part of
/// the places of its own-harness tests in the `assay_cli` package. The
/// project uses the stand-in packages, go_router, app_links,
/// webview_flutter and url_launcher among them.
void main() {
  const rule = LinkParameterOpenedUnchecked();

  group('link_parameter_opened_unchecked in the analyzer host', () {
    test('reports a link of a route and of app_links opened unchecked, at '
        'the address', () async {
      const source = '''
import 'package:app_links/app_links.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

void open(GoRouterState state, WebViewController view, AppLinks links) {
  view.loadRequest(Uri.parse(state.uri.queryParameters['url']!));
  links.uriLinkStream.listen((uri) => launchUrl(uri));
}
''';
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, "Uri.parse(state.uri.queryParameters['url']!)"),
          rangeOfText(source, 'uri', inside: 'launchUrl(uri)'),
        ]),
      );
    });

    test('is silent under a check of the link, for an address of a fixed '
        'host, for a link handed to project code and for the extra object '
        'of a route, which no link from outside carries', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(r'''
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

Uri checked(Uri uri) => uri;

Future<void> follow(GoRouterState state) async {
  if (state.uri.host == 'shop.dev') await launchUrl(state.uri);
  await launchUrl(Uri.parse('https://shop.dev/${state.pathParameters['id']}'));
  await launchUrl(checked(state.uri));
  await launchUrl(Uri.parse(state.extra! as String));
}
''', []),
      );
    });
  });
}
