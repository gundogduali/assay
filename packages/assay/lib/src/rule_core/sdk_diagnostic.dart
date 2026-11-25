import 'dart:io' show Platform;

import 'package:assay/src/configuration/configuration.dart';
import 'package:meta/meta.dart';

/// A release of the Dart SDK, by its major and minor version: the releases
/// in which the SDK's own diagnostics change.
///
/// A pre-release, such as `3.13.0-140.0.dev`, comes before the release it
/// leads to and after the one before that: what the release brings may or
/// may not be in it yet.
@immutable
abstract final class SdkRelease {
  /// Creates the release [major].[minor].
  const factory SdkRelease(int major, int minor) = _Release;

  const SdkRelease._();

  /// The release of the SDK that runs this program, read from its version.
  ///
  /// The command-line program and the standard analysis command it runs
  /// are run by the same SDK, and so are the analysis server and the plugins
  /// it loads. A version that cannot be read stands for a release before
  /// every other.
  static const SdkRelease running = _RunningRelease();

  /// The release that the version [version] of the SDK belongs to, as
  /// `dart --version` and `Platform.version` write it: `3.14.1 (stable)
  /// ...` belongs to 3.14, and `3.15.0-12.0.dev ...` is a pre-release of
  /// 3.15. `null` where [version] is no version of the SDK.
  static SdkRelease? parse(String version) {
    final match = _version.firstMatch(version);
    final major = int.tryParse(match?.namedGroup('major') ?? '');
    final minor = int.tryParse(match?.namedGroup('minor') ?? '');
    if (match == null || major == null || minor == null) return null;
    return _Release(
      major,
      minor,
      isPreRelease: match.namedGroup('preRelease') != null,
    );
  }

  /// The major, minor and patch version, and the pre-release after them.
  static final _version = RegExp(
    r'^(?<major>\d+)\.(?<minor>\d+)\.\d+(?<preRelease>-[0-9A-Za-z.-]+)?',
  );

  /// The major version.
  int get major;

  /// The minor version.
  int get minor;

  /// Whether this is a pre-release of [major].[minor] rather than the
  /// release itself.
  bool get isPreRelease;

  /// Whether this release is [release] or a later one. A pre-release of
  /// [release] has not reached it.
  bool hasReached(SdkRelease release) {
    if (major != release.major) return major > release.major;
    if (minor != release.minor) return minor > release.minor;
    return !isPreRelease || release.isPreRelease;
  }

  @override
  bool operator ==(Object other) =>
      other is SdkRelease &&
      other.major == major &&
      other.minor == minor &&
      other.isPreRelease == isPreRelease;

  @override
  int get hashCode => Object.hash(major, minor, isPreRelease);

  @override
  String toString() => '$major.$minor${isPreRelease ? ' (pre-release)' : ''}';
}

/// A release written as its two numbers.
final class _Release extends SdkRelease {
  const _Release(this.major, this.minor, {this.isPreRelease = false})
    : super._();

  @override
  final int major;

  @override
  final int minor;

  @override
  final bool isPreRelease;
}

/// The release of the SDK that runs this program, read once.
final class _RunningRelease extends SdkRelease {
  const _RunningRelease() : super._();

  /// A release before every other, which a version that cannot be read
  /// stands for: it has reached no release that a diagnostic names.
  static const _unknown = _Release(0, 0);

  static final SdkRelease _read =
      SdkRelease.parse(Platform.version) ?? _unknown;

  @override
  int get major => _read.major;

  @override
  int get minor => _read.minor;

  @override
  bool get isPreRelease => _read.isPreRelease;
}

/// A diagnostic of the Dart SDK that reports, from one release of the SDK
/// on, the defect that a rule of assay reports: a warning of the analyzer's
/// own, or an SDK lint.
///
/// A rule names it by its `reportedBySdk`, and leaves a place to it where
/// the standard analysis reports it, so that one defect at one place is one
/// violation.
@immutable
final class SdkDiagnostic {
  /// A warning of the analyzer's own, with the code [code], that the SDK
  /// reports from the release [since] on. It is on unless the configuration
  /// gives it the severity `ignore` under `analyzer.errors`.
  const SdkDiagnostic.warning(this.code, {required this.since})
    : isLint = false;

  /// The SDK lint [code], which reports the defect from the release [since]
  /// on. It is on where `linter.rules` switches it on and `analyzer.errors`
  /// does not give it the severity `ignore`.
  const SdkDiagnostic.lint(this.code, {required this.since}) : isLint = true;

  /// The code of the diagnostic, in lower case, as the standard analysis
  /// reports it.
  final String code;

  /// Whether the diagnostic is an SDK lint, which is off unless the
  /// configuration switches it on, rather than a warning, which is on
  /// unless the configuration ignores it.
  final bool isLint;

  /// The first release of the SDK that reports the defect this way.
  final SdkRelease since;

  /// Whether the standard analysis of the SDK release [sdk] reports this
  /// diagnostic in a project under [configuration]: [sdk] is [since] or a
  /// later release, and the configuration has the diagnostic on.
  ///
  /// It does not where [sdk] is `null`, which stands for no SDK, and not
  /// under a configuration in error: where assay may read the options
  /// apart from the analyzer, both report the defect rather than neither.
  bool isReportedUnder(
    Configuration configuration, {
    required SdkRelease? sdk,
  }) {
    if (sdk == null || !sdk.hasReached(since) || configuration.hasErrors) {
      return false;
    }
    if (configuration.analyzerErrors[code]?.value == _ignore) return false;
    return !isLint || (configuration.sdkLints[code]?.value ?? false);
  }

  /// The severity under `analyzer.errors` that silences a diagnostic.
  static const _ignore = 'ignore';

  @override
  bool operator ==(Object other) =>
      other is SdkDiagnostic &&
      other.code == code &&
      other.isLint == isLint &&
      other.since == since;

  @override
  int get hashCode => Object.hash(code, isLint, since);

  @override
  String toString() =>
      '${isLint ? 'the SDK lint' : 'the warning'} $code from $since on';
}
