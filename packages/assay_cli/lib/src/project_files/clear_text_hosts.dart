import 'package:assay/assay.dart';

/// The hosts that a platform setting may let the app reach in clear text
/// with no result of `cleartext_traffic_allowed`: the local hosts, as the
/// rule `cleartext_request` takes them, and those that the key
/// `allowed_hosts` of the check names.
final class ClearTextHosts {
  /// Creates the hosts beside the local ones that [allowed] names, each
  /// itself or, written `*.<name>`, every host below the name.
  ClearTextHosts(List<String> allowed)
    : _allowed = [for (final host in allowed) host.trim().toLowerCase()];

  final List<String> _allowed;

  /// Whether [host], a domain of a setting as written, may be reached in
  /// clear text: a local host or one of the allowed hosts. A range of
  /// addresses, `192.168.0.0/16`, is local where its address is and it is
  /// no wider than a local network of its kind, `/8` for IPv4 and `/7` for
  /// IPv6, so that `0.0.0.0/0` is none.
  bool mayBeReached(String host) {
    final name = host.trim().toLowerCase();
    if (_isAllowed(name)) return true;
    final slash = name.indexOf('/');
    if (slash < 0) return isLocalHost(name);
    final address = name.substring(0, slash);
    final length = int.tryParse(name.substring(slash + 1));
    final widest = address.contains(':') ? _widestIpv6 : _widestIpv4;
    return length != null && length >= widest && isLocalHost(address);
  }

  /// The length of the prefix of the widest local network of IPv4,
  /// `10.0.0.0/8`, and of IPv6, `fc00::/7`.
  static const _widestIpv4 = 8;
  static const _widestIpv6 = 7;

  bool _isAllowed(String host) => _allowed.any(
    (allowed) => allowed.startsWith('*.')
        ? host.endsWith(allowed.substring(1))
        : host == allowed,
  );
}
