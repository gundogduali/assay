import 'package:assay_cli/src/project_files/clear_text_hosts.dart';
import 'package:assay_cli/src/project_files/platform_files.dart';
import 'package:assay_cli/src/project_files/project_file_analysis.dart';
import 'package:assay_cli/src/project_files/project_file_facts.dart';
import 'package:assay_cli/src/project_files/property_list.dart';

/// The results of `cleartext_traffic_allowed` in the `Info.plist` files of
/// the iOS and the macOS app, read through [facts]: the keys of App
/// Transport Security under `NSAppTransportSecurity` that let the app load
/// over plain HTTP, each at its `<key>`.
///
/// - `NSAllowsArbitraryLoads` true, where none of
///   `NSAllowsArbitraryLoadsForMedia`, `NSAllowsArbitraryLoadsInWebContent`
///   and `NSAllowsLocalNetworking` is written: iOS 10 and macOS 10.12 and
///   later ignore it where one of them is, whatever its value.
/// - `NSAllowsArbitraryLoadsInWebContent` true, which lets the web views
///   load any page over plain HTTP.
/// - An exception domain whose `NSExceptionAllowsInsecureHTTPLoads` or
///   `NSTemporaryExceptionAllowsInsecureHTTPLoads` is true, for a domain
///   that is no local host and that [hosts] do not allow.
///
/// `NSAllowsArbitraryLoadsForMedia`, which Apple keeps for media that is
/// encrypted itself, and `NSAllowsLocalNetworking`, of local hosts alone,
/// are no result.
List<ProjectFileFinding> transportSecurityClearTextIn(
  ProjectFileFacts facts,
  ClearTextHosts hosts,
) => [
  for (final (plist, root) in PlatformFiles.infoPlistsIn(facts))
    if (root.dictionaryOf(_TransportSecurity._transportSecurity)
        case final security?)
      ..._TransportSecurity(plist, security).findings(hosts),
];

/// How to fix a result of `NSAllowsArbitraryLoads`.
const howToFixArbitraryLoads =
    'Remove NSAllowsArbitraryLoads and use HTTPS; for a host that has no '
    'TLS, add an exception domain for it alone.';

/// How to fix a result of `NSAllowsArbitraryLoadsInWebContent`.
const howToFixLoadsInWebContent =
    'Remove NSAllowsArbitraryLoadsInWebContent and load the pages over '
    'HTTPS; for a site that has no TLS, add an exception domain for it '
    'alone.';

/// How to fix a result of an exception domain.
const howToFixExceptionDomain =
    'Use HTTPS for the domain; a host of your local network that has no TLS '
    'can be named in allowed_hosts.';

/// The dictionary of App Transport Security of one `Info.plist`.
final class _TransportSecurity {
  _TransportSecurity(this._plist, this._security);

  final PlatformDocument _plist;
  final PlistDictionary _security;

  /// The keys that make iOS and macOS ignore `NSAllowsArbitraryLoads`.
  static const _narrower = [
    'NSAllowsArbitraryLoadsForMedia',
    'NSAllowsArbitraryLoadsInWebContent',
    'NSAllowsLocalNetworking',
  ];

  /// The keys of an exception domain that allow its insecure loads.
  static const _insecure = [
    'NSExceptionAllowsInsecureHTTPLoads',
    'NSTemporaryExceptionAllowsInsecureHTTPLoads',
  ];

  /// The key of the dictionary of App Transport Security.
  static const _transportSecurity = 'NSAppTransportSecurity';

  /// The key of the exception domains in it.
  static const _exceptionDomains = 'NSExceptionDomains';

  static const _thatWhoeverReads =
      'over plain HTTP, which whoever is on the network can read and change.';

  List<ProjectFileFinding> findings(ClearTextHosts hosts) => [
    if (_security.isTrue('NSAllowsArbitraryLoads') &&
        !_narrower.any(_security.holds))
      _at(
        (dictionary: _security, within: _transportSecurity),
        'NSAllowsArbitraryLoads',
        message:
            'NSAllowsArbitraryLoads switches App Transport Security off: the '
            'app may load any address $_thatWhoeverReads',
        howToFix: howToFixArbitraryLoads,
      ),
    if (_security.isTrue('NSAllowsArbitraryLoadsInWebContent'))
      _at(
        (dictionary: _security, within: _transportSecurity),
        'NSAllowsArbitraryLoadsInWebContent',
        message:
            'NSAllowsArbitraryLoadsInWebContent lets the web views of the '
            'app load any page $_thatWhoeverReads',
        howToFix: howToFixLoadsInWebContent,
      ),
    for (final entry
        in _security.dictionaryOf(_exceptionDomains)?.entries ??
            const <PlistEntry>[])
      if (_insecureOf(entry) case (
        final exception,
        final key,
      ) when !hosts.mayBeReached(entry.name))
        _at(
          (
            dictionary: exception,
            within: '$_transportSecurity/$_exceptionDomains/${entry.name}',
          ),
          key,
          message:
              'This exception of App Transport Security lets the app load '
              '${entry.name.trim()} $_thatWhoeverReads',
          howToFix: howToFixExceptionDomain,
        ),
  ];

  /// The dictionary of the exception domain of [entry] with its key that
  /// allows insecure loads, or `null` where no key does.
  static (PlistDictionary, String)? _insecureOf(PlistEntry entry) {
    final exception = entry.value;
    if (exception is! PlistDictionary) return null;
    final key = _insecure.where(exception.isTrue).firstOrNull;
    return key == null ? null : (exception, key);
  }

  /// A result at the `<key>` of [key] in the dictionary of [held], the
  /// value of its keys from the top of the property list, joined by `/`,
  /// which with [key] are the place of the result.
  ProjectFileFinding _at(
    ({PlistDictionary dictionary, String within}) held,
    String key, {
    required String message,
    required String howToFix,
  }) {
    final (:dictionary, :within) = held;
    final element = dictionary.entryOf(key)?.key ?? dictionary.element;
    return _plist
        .findingAt(
          element.start,
          element.end,
          message: message,
          howToFix: howToFix,
        )
        .placedAt('$within/$key');
  }
}
