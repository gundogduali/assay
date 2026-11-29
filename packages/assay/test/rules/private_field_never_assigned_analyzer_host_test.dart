import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `private_field_never_assigned`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = PrivateFieldNeverAssigned();

  /// Asserts that the rule reports [source] exactly at the first appearance
  /// of each of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts) rangeOfText(source, text),
        ]),
      );

  group('private_field_never_assigned in the analyzer host', () {
    test('a private field that nothing assigns and that is read', () async {
      await expectViolations(
        '''
class Holder {
  int? _never;

  int total() => _never ?? 0;
}
''',
        ['_never'],
      );
    });

    test('a private static field that nothing assigns and that is '
        'read', () async {
      await expectViolations(
        '''
abstract final class AppErrorBinding {
  static bool? _installed;

  static bool get installed => _installed ?? false;
}
''',
        ['_installed'],
      );
    });

    test('nothing for a private static field that its class or a function '
        'of the library assigns', () async {
      await expectViolations('''
abstract final class AppErrorBinding {
  static bool? _installed;
  static int? _calls;

  static void install() {
    if (_installed ?? false) return;
    _installed = true;
  }

  static int get calls => _calls ?? 0;
}

void count() => AppErrorBinding._calls = 1;
''', []);
    });

    test('a static field with a public name of a private class that nothing '
        'assigns and that is read, and nothing where a public type alias '
        'names the class', () async {
      await expectViolations(
        '''
class _Settings {
  static String? theme;

  static String themeOrDefault() => theme ?? 'light';
}

class _Options {
  static bool? verbose;

  static bool get isVerbose => verbose ?? false;
}

typedef Options = _Options;

String themeOf() => _Settings.theme ?? 'light';
''',
        ['theme'],
      );
    });

    test('nothing for a field that a part of the library assigns', () async {
      await inAnalyzerHost(rule, (host) async {
        host.newFile('${host.testPackageLibPath}/setter.dart', '''
part of 'test.dart';

void fill(Holder holder) => holder._value = 1;
''');
        await host.assertViolations('''
part 'setter.dart';

class Holder {
  int? _value;

  int total() => _value ?? 0;
}
''', []);
      });
    });
  });
}
