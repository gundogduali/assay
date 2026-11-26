import 'package:assay/assay.dart';
import 'package:assay_cli/src/project_files/app_transport_security.dart';
import 'package:assay_cli/src/project_files/clear_text_hosts.dart';
import 'package:assay_cli/src/project_files/platform_files.dart';
import 'package:assay_cli/src/project_files/project_file_analysis.dart';
import 'package:assay_cli/src/project_files/project_file_facts.dart';
import 'package:assay_cli/src/project_files/release_manifests.dart';
import 'package:assay_cli/src/project_files/xml_elements.dart';

/// `cleartext_traffic_allowed`: a platform setting that lets the app send
/// or load clear text over the network, which whoever is on the network
/// can read and change.
///
/// On Android, in the manifests that a release build is made of (see
/// [ReleaseManifests]): `android:usesCleartextTraffic="true"` on the
/// application where it names no network security configuration, which
/// Android 7 and later take in place of the attribute; and in the
/// configuration it names, a `<base-config>` that permits clear text, and
/// a `<domain-config>` that permits it to a domain that is no local host
/// and that `allowed_hosts` does not name, with the domains of the
/// configurations inside it that set nothing themselves. The
/// `<debug-overrides>`, which a release build ignores, are not read. On iOS
/// and macOS, the keys of App Transport Security that
/// [transportSecurityClearTextIn] reads.
///
/// An absent setting is the default of the platform and no result: Android
/// 9 and later refuse clear text by default and App Transport Security
/// refuses it unless an `Info.plist` says otherwise.
final class CleartextTrafficAllowed implements ProjectFileAnalysis {
  /// Creates the check.
  const CleartextTrafficAllowed();

  /// How to fix a result of `android:usesCleartextTraffic`.
  static const howToFixAttribute =
      'Remove android:usesCleartextTraffic and use HTTPS; let a host that '
      'has no TLS have clear text alone, in a domain-config of a network '
      'security configuration.';

  /// How to fix a result of a `<base-config>`.
  static const howToFixBase =
      'Set cleartextTrafficPermitted to false in base-config, or leave it '
      'out, and let each host that has no TLS have clear text alone, in a '
      'domain-config.';

  /// How to fix a result of a `<domain-config>`.
  static const howToFixDomains =
      'Use HTTPS for these hosts; a host of your local network that has no '
      'TLS can be named in allowed_hosts.';

  static const _whoeverReads =
      'which whoever is on the network can read and change.';

  @override
  ProjectFileCheck get check => ProjectFileCheck.cleartextTrafficAllowed;

  @override
  List<ProjectFileFinding> findingsIn(
    ProjectFileFacts facts,
    RuleParameters parameters,
  ) {
    final hosts = ClearTextHosts(
      parameters.valueOf(ProjectFileCheck.allowedHosts),
    );
    return [
      ..._inManifests(facts, hosts),
      ...transportSecurityClearTextIn(facts, hosts),
    ];
  }

  /// The results in the manifests of a release build and in the network
  /// security configuration they name, read through [facts].
  static List<ProjectFileFinding> _inManifests(
    ProjectFileFacts facts,
    ClearTextHosts hosts,
  ) {
    final manifests = ReleaseManifests.readFrom(facts);
    final named = manifests.attributeOf('networkSecurityConfig');
    if (named == null) {
      return [
        for (final (manifest, attribute) in manifests.writtenTrue(
          'usesCleartextTraffic',
        ))
          manifest.findingAt(
            attribute.start,
            attribute.end,
            message:
                'android:usesCleartextTraffic lets the app send any request '
                'over plain HTTP, $_whoeverReads',
            howToFix: howToFixAttribute,
          ),
      ];
    }
    final (_, reference) = named;
    final configuration = PlatformFiles.networkSecurityConfigurationIn(
      facts,
      reference.value,
    );
    return configuration == null
        ? const []
        : _inConfiguration(configuration, hosts);
  }

  /// The results in [configuration], a network security configuration.
  static List<ProjectFileFinding> _inConfiguration(
    PlatformDocument configuration,
    ClearTextHosts hosts,
  ) {
    final root = configuration.root;
    if (root.localName != 'network-security-config' || root.namespace != null) {
      return const [];
    }
    return [
      for (final base in root.childrenNamed('base-config'))
        if (_permitting(base) case final permitted?)
          configuration.findingAt(
            permitted.start,
            permitted.end,
            message:
                'This network security configuration lets the app send '
                'clear text to any host, $_whoeverReads',
            howToFix: howToFixBase,
          ),
      for (final domains in _domainConfigurationsIn(root))
        ?_ofDomains(configuration, domains, hosts),
    ];
  }

  /// The result of [domains], a `<domain-config>` of [configuration], where
  /// it permits clear text to a domain that is no local host and that
  /// [hosts] do not allow; else `null`.
  static ProjectFileFinding? _ofDomains(
    PlatformDocument configuration,
    XmlElement domains,
    ClearTextHosts hosts,
  ) {
    final permitted = _permitting(domains);
    if (permitted == null) return null;
    final reached = [
      for (final domain in _domainsPermittedBy(domains))
        if (!hosts.mayBeReached(domain)) domain,
    ];
    if (reached.isEmpty) return null;
    final others = switch (reached.length - 1) {
      0 => '',
      1 => ' and 1 other host',
      final count => ' and $count other hosts',
    };
    return configuration.findingAt(
      permitted.start,
      permitted.end,
      message:
          'This network security configuration lets the app send clear text '
          'to ${reached.first}$others, $_whoeverReads',
      howToFix: howToFixDomains,
    );
  }

  /// The attribute `cleartextTrafficPermitted` of [element] where it is
  /// written true, or `null`.
  static XmlAttribute? _permitting(XmlElement element) =>
      switch (element.attribute(_permitted)) {
        final attribute? when attribute.isTrue => attribute,
        _ => null,
      };

  static const _permitted = 'cleartextTrafficPermitted';

  /// Every `<domain-config>` below [element], at any depth.
  static Iterable<XmlElement> _domainConfigurationsIn(
    XmlElement element,
  ) sync* {
    for (final domains in element.childrenNamed(_domainConfiguration)) {
      yield domains;
      yield* _domainConfigurationsIn(domains);
    }
  }

  static const _domainConfiguration = 'domain-config';

  /// The domains that what [domains], a `<domain-config>`, permits applies
  /// to: its own, and those of the configurations inside it that do not
  /// write the attribute themselves and so take its value.
  static Iterable<String> _domainsPermittedBy(XmlElement domains) sync* {
    for (final domain in domains.childrenNamed('domain')) {
      if (domain.text.trim() case final name when name.isNotEmpty) yield name;
    }
    for (final inner in domains.childrenNamed(_domainConfiguration)) {
      if (inner.attribute(_permitted) == null) {
        yield* _domainsPermittedBy(inner);
      }
    }
  }
}
