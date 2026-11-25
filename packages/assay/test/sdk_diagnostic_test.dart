import 'dart:io';

import 'package:assay/assay.dart';
import 'package:test/test.dart';

final Uri _root = Uri.parse('file:///project/analysis_options.yaml');

const _core = 'package:assay_lints/core.yaml';

const _corePreset = '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: true
''';

/// The configuration of a project whose root options file adopts the core
/// preset and holds [text] beside it.
Configuration _read(String text) => readConfiguration(
  optionsFile: _root,
  text: 'include: $_core\n$text',
  readIncluded: (address) => '$address' == _core ? _corePreset : null,
  rules: ruleRegistry,
);

const _warning = SdkDiagnostic.warning(
  'some_warning',
  since: SdkRelease(3, 13),
);

const _lint = SdkDiagnostic.lint('some_lint', since: SdkRelease(3, 12));

void main() {
  group('a release of the SDK', () {
    test('is read from the version of the SDK as Platform.version and '
        '`dart --version` write it, a pre-release apart from the release it '
        'leads to', () {
      expect(
        SdkRelease.parse(
          '3.14.1 (stable) (Tue Nov 4 00:00:00 2026 +0000) on "macos_arm64"',
        ),
        const SdkRelease(3, 14),
      );
      expect(SdkRelease.parse('3.11.3'), const SdkRelease(3, 11));
      final preRelease = SdkRelease.parse('3.15.0-12.0.dev (dev) on "x"');
      expect(preRelease?.major, 3);
      expect(preRelease?.minor, 15);
      expect(preRelease?.isPreRelease, isTrue);
      expect(preRelease, isNot(const SdkRelease(3, 15)));
      expect(SdkRelease.parse('Dart SDK'), isNull);
      expect(SdkRelease.parse(''), isNull);
    });

    test('that runs the program is the one its version names', () {
      expect(SdkRelease.running, SdkRelease.parse(Platform.version));
      expect(SdkRelease.running.hasReached(const SdkRelease(3, 11)), isTrue);
    });

    test('has reached itself and every earlier release, and no later one; '
        'a pre-release has not reached the release it leads to', () {
      const release = SdkRelease(3, 13);
      final preRelease = SdkRelease.parse('3.13.0-140.0.dev');

      expect(release.hasReached(release), isTrue);
      expect(release.hasReached(const SdkRelease(3, 12)), isTrue);
      expect(release.hasReached(const SdkRelease(3, 14)), isFalse);
      expect(const SdkRelease(4, 0).hasReached(release), isTrue);
      expect(release.hasReached(const SdkRelease(4, 0)), isFalse);
      expect(preRelease?.hasReached(release), isFalse);
      expect(preRelease?.hasReached(const SdkRelease(3, 12)), isTrue);
    });
  });

  group('a warning of the SDK is reported under a configuration', () {
    final plain = _read('');

    test('from its release on, and on no release before it or no SDK', () {
      expect(
        _warning.isReportedUnder(plain, sdk: const SdkRelease(3, 13)),
        isTrue,
      );
      expect(
        _warning.isReportedUnder(plain, sdk: const SdkRelease(3, 14)),
        isTrue,
      );
      expect(
        _warning.isReportedUnder(plain, sdk: const SdkRelease(3, 12)),
        isFalse,
      );
      expect(
        _warning.isReportedUnder(
          plain,
          sdk: SdkRelease.parse('3.13.0-140.0.dev'),
        ),
        isFalse,
      );
      expect(_warning.isReportedUnder(plain, sdk: null), isFalse);
    });

    test('unless `analyzer.errors` ignores it; another severity keeps it '
        'reported', () {
      final ignored = _read('''
analyzer:
  errors:
    some_warning: ignore
''');
      final falseIgnores = _read('''
analyzer:
  errors:
    some_warning: false
''');
      final lowered = _read('''
analyzer:
  errors:
    some_warning: info
''');
      const sdk = SdkRelease(3, 14);

      expect(_warning.isReportedUnder(ignored, sdk: sdk), isFalse);
      expect(_warning.isReportedUnder(falseIgnores, sdk: sdk), isFalse);
      expect(_warning.isReportedUnder(lowered, sdk: sdk), isTrue);
    });

    test('in error, under which it is not', () {
      final inError = _read('''
assay:
  rules:
    no_such_rule: {}
''');

      expect(inError.hasErrors, isTrue);
      expect(
        _warning.isReportedUnder(inError, sdk: const SdkRelease(3, 14)),
        isFalse,
      );
    });
  });

  group('an SDK lint is reported under a configuration', () {
    const sdk = SdkRelease(3, 14);

    test('only where `linter.rules` switches it on, by a list or a map', () {
      final listed = _read('''
linter:
  rules:
    - some_lint
''');
      final mapped = _read('''
linter:
  rules:
    some_lint: true
''');
      final off = _read('''
linter:
  rules:
    some_lint: false
''');

      expect(_lint.isReportedUnder(listed, sdk: sdk), isTrue);
      expect(_lint.isReportedUnder(mapped, sdk: sdk), isTrue);
      expect(_lint.isReportedUnder(off, sdk: sdk), isFalse);
      expect(_lint.isReportedUnder(_read(''), sdk: sdk), isFalse);
    });

    test('from its release on, and not where `analyzer.errors` ignores '
        'it', () {
      final on = _read('''
linter:
  rules:
    - some_lint
''');
      final ignored = _read('''
linter:
  rules:
    - some_lint
analyzer:
  errors:
    some_lint: ignore
''');

      expect(_lint.isReportedUnder(on, sdk: const SdkRelease(3, 12)), isTrue);
      expect(_lint.isReportedUnder(on, sdk: const SdkRelease(3, 11)), isFalse);
      expect(_lint.isReportedUnder(ignored, sdk: sdk), isFalse);
    });
  });
}
