/// `cleartext_traffic_allowed` on small projects on disk: the settings of
/// Android and of App Transport Security that let the app send clear text,
/// the local and allowed hosts, and the settings the platforms ignore.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/platform_projects.dart';

void main() {
  group('cleartext_traffic_allowed, on Android,', () {
    test('says nothing of the manifest of the template, nor of the '
        'property lists of the templates, which leave clear text to the '
        'default of the platform', () async {
      final result = await _run({
        mainManifest: templateManifest,
        _iosPlist: infoPlist('\t<key>LSRequiresIPhoneOS</key>\n\t<true/>\n'),
        _macosPlist: infoPlist(''),
      });

      expect(result.violations, isEmpty);
      expect(result.files.map((file) => file.path), [
        mainManifest,
        _iosPlist,
        _macosPlist,
      ]);
    });

    test('reports android:usesCleartextTraffic written true, at the '
        'attribute', () async {
      final result = await _run({
        mainManifest: manifest(
          attributes: ' android:usesCleartextTraffic="true"',
        ),
      });

      expect(placedIn(result), ['$mainManifest:3:39-3:74']);
      expect(messagesOf(result), [
        'android:usesCleartextTraffic lets the app send any request over '
            'plain HTTP, which whoever is on the network can read and '
            'change.',
      ]);
    });

    test('says nothing of android:usesCleartextTraffic where a network '
        'security configuration is named, which Android takes in its place, '
        'and judges the configuration', () async {
      final result = await _run({
        mainManifest: manifest(
          attributes:
              ' android:usesCleartextTraffic="true"\n'
              '        android:networkSecurityConfig="@xml/network"',
        ),
        _mainConfiguration: _configuration(
          '    <base-config cleartextTrafficPermitted="false"/>\n',
        ),
      });

      expect(result.violations, isEmpty);
      expect(result.files.map((file) => file.path), [
        mainManifest,
        _mainConfiguration,
      ]);
    });

    test('reports a base configuration that permits clear text, at the '
        'attribute in the configuration', () async {
      final result = await _run({
        mainManifest: _naming('@xml/network'),
        _mainConfiguration: _configuration(
          '    <base-config cleartextTrafficPermitted="true"/>\n',
        ),
      });

      expect(placedIn(result), ['$_mainConfiguration:3:18-3:50']);
      expect(messagesOf(result), [
        'This network security configuration lets the app send clear text '
            'to any host, which whoever is on the network can read and '
            'change.',
      ]);
    });

    test('reports a domain configuration that permits clear text to a host '
        'that is not local, naming it, with the hosts of the configurations '
        'inside it that do not set the attribute, and nothing of one of '
        'local hosts or of the debug overrides', () async {
      final result = await _run({
        mainManifest: _naming('@xml/network'),
        _mainConfiguration: _configuration(
          '    <domain-config cleartextTrafficPermitted="true">\n'
          '        <domain>localhost</domain>\n'
          '        <domain includeSubdomains="true">10.0.2.2</domain>\n'
          '    </domain-config>\n'
          '    <domain-config cleartextTrafficPermitted="true">\n'
          '        <domain>media.shop.dev</domain>\n'
          '        <domain-config>\n'
          '            <domain>cdn.shop.dev</domain>\n'
          '        </domain-config>\n'
          '        <domain-config cleartextTrafficPermitted="false">\n'
          '            <domain>api.shop.dev</domain>\n'
          '        </domain-config>\n'
          '    </domain-config>\n'
          '    <debug-overrides>\n'
          '        <trust-anchors><certificates src="user"/></trust-anchors>\n'
          '    </debug-overrides>\n',
        ),
      });

      expect(placedIn(result), ['$_mainConfiguration:7:20-7:52']);
      expect(messagesOf(result), [
        'This network security configuration lets the app send clear text '
            'to media.shop.dev and 1 other host, which whoever is on the '
            'network can read and change.',
      ]);
    });

    test('reads the configuration of the release build type where it has '
        'one, which a release build takes over that of the main source '
        'set', () async {
      final result = await _run({
        mainManifest: _naming('@xml/network'),
        _mainConfiguration: _configuration(
          '    <base-config cleartextTrafficPermitted="true"/>\n',
        ),
        'android/app/src/release/res/xml/network.xml': _configuration(
          '    <base-config cleartextTrafficPermitted="false"/>\n',
        ),
      });

      expect(result.violations, isEmpty);
    });

    test('says nothing of the hosts that allowed_hosts names, by name or '
        'below a name, with or without a final dot and an address of IPv6 '
        'with or without its brackets', () async {
      final result = await _run(
        {
          mainManifest: _naming('@xml/network'),
          _mainConfiguration: _configuration(
            '    <domain-config cleartextTrafficPermitted="true">\n'
            '        <domain>printer.lan</domain>\n'
            '        <domain>Camera.Office.Corp</domain>\n'
            '        <domain>scanner.lan.</domain>\n'
            '        <domain>2001:db8::1</domain>\n'
            '    </domain-config>\n',
          ),
        },
        options:
            '    cleartext_traffic_allowed:\n'
            "      allowed_hosts: [printer.lan, '*.corp', scanner.lan,\n"
            "        '[2001:db8::1]']\n",
      );

      expect(result.violations, isEmpty);
    });
  });

  group('cleartext_traffic_allowed, on iOS and macOS,', () {
    test('reports NSAllowsArbitraryLoads at its key, in the property list '
        'of iOS and in that of macOS', () async {
      final arbitrary = infoPlist(
        '\t<key>NSAppTransportSecurity</key>\n'
        '\t<dict>\n'
        '\t\t<key>NSAllowsArbitraryLoads</key>\n'
        '\t\t<true/>\n'
        '\t</dict>\n',
      );
      final result = await _run({_iosPlist: arbitrary, _macosPlist: arbitrary});

      expect(placedIn(result), [
        '$_iosPlist:9:3-9:36',
        '$_macosPlist:9:3-9:36',
      ]);
      expect(messagesOf(result).first, _arbitraryLoads);
    });

    test('reports only NSAllowsArbitraryLoadsInWebContent where it is '
        'written beside NSAllowsArbitraryLoads, which iOS then ignores, and '
        'nothing where NSAllowsLocalNetworking is', () async {
      final inWebContent = await _run({
        _iosPlist: _transportSecurity(
          '\t\t<key>NSAllowsArbitraryLoads</key>\n'
          '\t\t<true/>\n'
          '\t\t<key>NSAllowsArbitraryLoadsInWebContent</key>\n'
          '\t\t<true/>\n',
        ),
      });
      final local = await _run({
        _iosPlist: _transportSecurity(
          '\t\t<key>NSAllowsArbitraryLoads</key>\n'
          '\t\t<true/>\n'
          '\t\t<key>NSAllowsLocalNetworking</key>\n'
          '\t\t<true/>\n',
        ),
      });

      expect(placedIn(inWebContent), ['$_iosPlist:11:3-11:48']);
      expect(messagesOf(inWebContent), [
        'NSAllowsArbitraryLoadsInWebContent lets the web views of the app '
            'load any page over plain HTTP, which whoever is on the network '
            'can read and change.',
      ]);
      expect(local.violations, isEmpty);
    });

    test('reports an exception domain that allows insecure loads of a host '
        'that is not local, at the key, and nothing of a local host, an '
        'allowed one or a local range', () async {
      final result = await _run(
        {
          _iosPlist: _transportSecurity(
            '\t\t<key>NSExceptionDomains</key>\n'
            '\t\t<dict>\n'
            '\t\t\t<key>localhost</key>\n'
            '\t\t\t<dict>\n'
            '\t\t\t\t<key>NSExceptionAllowsInsecureHTTPLoads</key>\n'
            '\t\t\t\t<true/>\n'
            '\t\t\t</dict>\n'
            '\t\t\t<key>192.168.0.0/16</key>\n'
            '\t\t\t<dict>\n'
            '\t\t\t\t<key>NSExceptionAllowsInsecureHTTPLoads</key>\n'
            '\t\t\t\t<true/>\n'
            '\t\t\t</dict>\n'
            '\t\t\t<key>printer.lan</key>\n'
            '\t\t\t<dict>\n'
            '\t\t\t\t<key>NSExceptionAllowsInsecureHTTPLoads</key>\n'
            '\t\t\t\t<true/>\n'
            '\t\t\t</dict>\n'
            '\t\t\t<key>media.shop.dev</key>\n'
            '\t\t\t<dict>\n'
            '\t\t\t\t<key>NSIncludesSubdomains</key>\n'
            '\t\t\t\t<true/>\n'
            '\t\t\t\t<key>NSTemporaryExceptionAllowsInsecureHTTPLoads</key>\n'
            '\t\t\t\t<true/>\n'
            '\t\t\t</dict>\n'
            '\t\t\t<key>0.0.0.0/0</key>\n'
            '\t\t\t<dict>\n'
            '\t\t\t\t<key>NSExceptionAllowsInsecureHTTPLoads</key>\n'
            '\t\t\t\t<true/>\n'
            '\t\t\t</dict>\n'
            '\t\t</dict>\n',
          ),
        },
        options:
            '    cleartext_traffic_allowed:\n'
            '      allowed_hosts: [printer.lan]\n',
      );

      expect(placedIn(result), [
        '$_iosPlist:30:5-30:59',
        '$_iosPlist:35:5-35:50',
      ]);
      expect(messagesOf(result), [
        'This exception of App Transport Security lets the app load '
            'media.shop.dev over plain HTTP, which whoever is on the network '
            'can read and change.',
        'This exception of App Transport Security lets the app load '
            '0.0.0.0/0 over plain HTTP, which whoever is on the network can '
            'read and change.',
      ]);
    });

    test('tells the results of two exception domains apart by their '
        'domains, each the first of its kind, not by an ordinal', () async {
      String domain(String name) =>
          '\t\t\t<key>$name</key>\n'
          '\t\t\t<dict>\n'
          '\t\t\t\t<key>NSExceptionAllowsInsecureHTTPLoads</key>\n'
          '\t\t\t\t<true/>\n'
          '\t\t\t</dict>\n';
      final result = await _run({
        _iosPlist: _transportSecurity(
          '\t\t<key>NSExceptionDomains</key>\n'
          '\t\t<dict>\n'
          '${domain('shop.dev')}${domain('media.shop.dev')}'
          '\t\t</dict>\n',
        ),
      });

      final [first, second] = [
        for (final violation in result.violations) violation.fingerprint,
      ];
      expect([first.ordinal, second.ordinal], [0, 0]);
      expect(first.lineDigest, isNot(second.lineDigest));
    });

    test('does not judge a binary property list nor one that is no '
        'property list, and names each', () async {
      final result = await _run({
        _iosPlist: 'bplist00\u0001\u0002',
        _macosPlist: '<plist><dict><key>A</key></dict></plist>\n',
      });

      expect(result.violations, isEmpty);
      expect(result.files, isEmpty);
      expect(result.projectFiles?.whyNotChecked, [
        '`$_iosPlist` is a binary property list, so no check judged it.',
        '`$_macosPlist` is no property list, so no check judged it: The key '
            'A has no value, at line 1.',
      ]);
    });
  });
}

const _iosPlist = 'ios/Runner/Info.plist';
const _macosPlist = 'macos/Runner/Info.plist';
const _mainConfiguration = 'android/app/src/main/res/xml/network.xml';

const _arbitraryLoads =
    'NSAllowsArbitraryLoads switches App Transport Security off: the app may '
    'load any address over plain HTTP, which whoever is on the network can '
    'read and change.';

/// A manifest whose application names the network security configuration
/// [reference].
String _naming(String reference) =>
    manifest(attributes: ' android:networkSecurityConfig="$reference"');

/// A network security configuration that holds [elements].
String _configuration(String elements) =>
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<network-security-config>\n'
    '$elements'
    '</network-security-config>\n';

/// An `Info.plist` whose App Transport Security dictionary holds
/// [entries].
String _transportSecurity(String entries) => infoPlist(
  '\t<key>NSAppTransportSecurity</key>\n'
  '\t<dict>\n'
  '$entries'
  '\t</dict>\n',
);

Future<AssayResult> _run(Map<String, String> files, {String options = ''}) =>
    runProjectFileCheck('cleartext_traffic_allowed', files, options: options);
