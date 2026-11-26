/// What a local host is: a host that a request to does not leave the
/// device, the emulator or the local network, or a name that no host on
/// the internet can have.
library;

/// Whether [host], the host of a URL as it is written, is a local host:
///
/// - `localhost` and a name below it, the loopback addresses
///   `127.0.0.0/8` and `::1`, and `0.0.0.0`;
/// - the private networks `10.0.0.0/8` (which holds the address the
///   Android emulator gives the computer it runs on, `10.0.2.2`),
///   `172.16.0.0/12` and `192.168.0.0/16`, the link-local `169.254.0.0/16`,
///   and the local and link-local addresses of IPv6, `fc00::/7` and
///   `fe80::/10`;
/// - a name of one label, which only a local network resolves, and a name
///   below `local`, `home.arpa` or `internal`;
/// - the names reserved for examples and tests: `example.com`,
///   `example.net` and `example.org` and the names below them, and the
///   names below `example`, `test`, `invalid` and `localhost`.
///
/// A host is compared as [plainHostOf] gives it: without regard to case,
/// without a final dot, and an address of IPv6 with or without its
/// brackets.
bool isLocalHost(String host) {
  final name = plainHostOf(host);
  if (name.isEmpty) return false;
  if (name.contains(':')) return _isLocalIpv6(name);
  final ipv4 = _ipv4Of(name);
  if (ipv4 != null) return _isLocalIpv4(ipv4);
  return !name.contains('.') ||
      _localNames.contains(name) ||
      _localSuffixes.any((suffix) => name.endsWith('.$suffix'));
}

/// [host] as hosts are compared: in lower case, without white space
/// around it and without a final dot, and an address of IPv6 without its
/// brackets.
String plainHostOf(String host) {
  var name = host.trim().toLowerCase();
  if (name.endsWith('.')) name = name.substring(0, name.length - 1);
  if (name.startsWith('[') && name.endsWith(']')) {
    name = name.substring(1, name.length - 1);
  }
  return name;
}

/// Whether [hosts], each a host itself or, written `*.<name>`, every host
/// below the name, names [host], all of them compared as [plainHostOf]
/// gives them: the hosts that a rule parameter or a key `allowed_hosts`
/// names.
bool isNamedHost(String host, Iterable<String> hosts) {
  final name = plainHostOf(host);
  return hosts
      .map(plainHostOf)
      .any(
        (named) => named.startsWith('*.')
            ? name.endsWith(named.substring(1))
            : name == named,
      );
}

/// The names that are local hosts themselves.
const _localNames = {'example.com', 'example.net', 'example.org'};

/// The names whose names below them are local hosts.
const _localSuffixes = [
  'localhost',
  'local',
  'home.arpa',
  'internal',
  'example',
  'example.com',
  'example.net',
  'example.org',
  'test',
  'invalid',
];

/// The four numbers of [name] where it is an address of IPv4, written as
/// four decimal numbers from 0 to 255 joined by dots, and `null` where it
/// is not one.
List<int>? _ipv4Of(String name) {
  final parts = name.split('.');
  if (parts.length != _ipv4Parts) return null;
  final numbers = <int>[];
  for (final part in parts) {
    final number = _decimal.hasMatch(part) ? int.parse(part) : null;
    if (number == null || number > _greatestOctet) return null;
    numbers.add(number);
  }
  return numbers;
}

const _ipv4Parts = 4;
const _greatestOctet = 255;
final _decimal = RegExp(r'^[0-9]{1,3}$');

/// Whether the address of IPv4 [address], its four numbers, is a loopback
/// address, an address of a private or a link-local network, or `0.0.0.0`.
bool _isLocalIpv4(List<int> address) =>
    _localIpv4Starts.any((start) => _sameAt(address, start, start.length)) ||
    (address.first == _private172.first &&
        address[1] >= _private172.lowest &&
        address[1] <= _private172.highest);

/// Whether [address] and [start] begin with the same [count] numbers.
bool _sameAt(List<int> address, List<int> start, int count) {
  for (var index = 0; index < count; index++) {
    if (address[index] != start[index]) return false;
  }
  return true;
}

/// The first numbers of the local networks of IPv4 that end at a dot:
/// the loopback `127.0.0.0/8`, the private `10.0.0.0/8` and
/// `192.168.0.0/16`, the link-local `169.254.0.0/16`, and `0.0.0.0`.
const List<List<int>> _localIpv4Starts = [
  [127],
  [10],
  [192, 168],
  [169, 254],
  [0, 0, 0, 0],
];

/// The private network `172.16.0.0/12`: its first number and the range of
/// its second.
const ({int first, int lowest, int highest}) _private172 = (
  first: 172,
  lowest: 16,
  highest: 31,
);

/// Whether [address], an address of IPv6 in lower case, is the loopback
/// address, the unspecified one, or one of a local or a link-local network.
bool _isLocalIpv6(String address) =>
    address == '::1' ||
    address == '::' ||
    address.startsWith('fc') ||
    address.startsWith('fd') ||
    _linkLocalIpv6.hasMatch(address);

/// The start of an address of IPv6 of a link-local network, `fe80::/10`.
final _linkLocalIpv6 = RegExp('^fe[89ab]');
