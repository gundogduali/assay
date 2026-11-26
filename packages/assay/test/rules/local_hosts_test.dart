import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  group('a local host', () {
    test('is localhost and a name below it, the loopback addresses and the '
        'unspecified one, without regard to case, a final dot or brackets', () {
      for (final host in const [
        'localhost',
        'LOCALHOST',
        'localhost.',
        'api.localhost',
        '127.0.0.1',
        '127.1.2.3',
        '::1',
        '[::1]',
        '0.0.0.0',
      ]) {
        expect(isLocalHost(host), isTrue, reason: host);
      }
    });

    test('is an address of a private or a link-local network, the Android '
        "emulator's computer among them, of IPv4 and of IPv6", () {
      for (final host in const [
        '10.0.2.2',
        '10.0.3.2',
        '10.250.1.1',
        '172.16.0.1',
        '172.31.255.255',
        '192.168.1.20',
        '169.254.1.1',
        'fd12:3456::1',
        'fc00::1',
        'fe80::1',
        '[fe80::1]',
      ]) {
        expect(isLocalHost(host), isTrue, reason: host);
      }
    });

    test('is a name of one label, a name below local, home.arpa or internal, '
        'and a name reserved for examples and tests', () {
      for (final host in const [
        'printer',
        'printer.local',
        'nas.home.arpa',
        'db.internal',
        'example.com',
        'api.example.com',
        'example.net',
        'example.org',
        'shop.example',
        'app.test',
        'nothing.invalid',
      ]) {
        expect(isLocalHost(host), isTrue, reason: host);
      }
    });

    test('is no host of the internet, no address outside the private '
        'networks and no name only like a local one', () {
      for (final host in const [
        'api.github.com',
        'API.Shop.Dev',
        '8.8.8.8',
        '11.0.0.1',
        '172.15.0.1',
        '172.32.0.1',
        '192.169.0.1',
        '256.1.1.1',
        '2001:db8::1',
        'printer.lan',
        'example.co',
        'myexample.com',
        'local.shop.dev',
        '',
      ]) {
        expect(isLocalHost(host), isFalse, reason: host);
      }
    });
  });

  group('a host that a list of hosts names', () {
    test('is one of them or below one written *.<name>, compared as a local '
        'host is: in any case, with or without a final dot, and an address '
        'of IPv6 with or without its brackets', () {
      const allowed = ['Printer.lan', '*.corp', 'camera.lan.', '2001:db8::1'];
      for (final host in const [
        'printer.lan',
        'PRINTER.LAN.',
        'nas.office.corp',
        'nas.office.corp.',
        'camera.lan',
        '[2001:db8::1]',
        '2001:DB8::1',
      ]) {
        expect(isNamedHost(host, allowed), isTrue, reason: host);
      }
      for (final host in const [
        'scanner.lan',
        'corp',
        'lan',
        '[2001:db8::2]',
      ]) {
        expect(isNamedHost(host, allowed), isFalse, reason: host);
      }
      expect(isNamedHost('[2001:db8::2]', const ['[2001:db8::2]']), isTrue);
    });
  });
}
