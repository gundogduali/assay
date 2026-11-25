import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = PrivateExceptionThrown();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places, {
    Map<String, String> beside = const {},
  }) async {
    expect(await violationsOf(rule, source, placed: Placed(beside: beside)), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('private_exception_thrown declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'private_exception_thrown');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('private_exception_thrown reports', () {
    test('a private exception that the library throws and never catches by '
        'its type, at its name, with the message and the how-to-fix text of '
        'the rule', () async {
      const source = '''
class _QuotaExceeded implements Exception {
  _QuotaExceeded(this.limit);
  final int limit;
}

void upload(int size) {
  if (size > 10) throw _QuotaExceeded(10);
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, '_QuotaExceeded', inside: 'class _QuotaExceeded'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('one that extends a private exception, one created with a named '
        'constructor for a future, and one created in a part', () async {
      await expectReported(
        '''
part 'part.dart';

class _StoreException implements Exception {}

class _Missing extends _StoreException {}

class _Timeout implements Exception {
  _Timeout.after(this.seconds);
  final int seconds;
}

class _Closed implements Exception {}

Future<void> load(bool found) async {
  if (!found) throw _Missing();
  await Future<void>.error(_Timeout.after(3));
}
''',
        [
          ('_Missing', 'class _Missing'),
          ('_Timeout', 'class _Timeout'),
          ('_Closed', 'class _Closed'),
        ],
        beside: {
          'lib/part.dart': '''
part of 'source.dart';

void close() => throw _Closed();
''',
        },
      );
    });
  });

  group('private_exception_thrown is silent for', () {
    test('a private exception the library catches by its type, tests with '
        'is or matches in a pattern', () async {
      await expectReported('''
class _Stopped implements Exception {}

class _Skipped implements Exception {}

class _Done implements Exception {}

int run(List<int> steps) {
  try {
    for (final step in steps) {
      if (step < 0) throw _Stopped();
      if (step == 0) throw _Skipped();
      if (step > 9) throw _Done();
    }
  } on _Stopped {
    return 1;
  } catch (error) {
    if (error is _Skipped) return 2;
    return switch (error) {
      _Done() => 3,
      _ => 4,
    };
  }
  return 0;
}
''', []);
    });

    test('a public exception, a private one that extends or implements a '
        'public exception type, a private error, a private exception that is '
        'never created, and a private class that is no exception', () async {
      await expectReported('''
import 'dart:io';

class QuotaExceeded implements Exception {}

class _Over extends QuotaExceeded {}

class _Refused implements SocketException {
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Broken extends Error {}

class _Unused implements Exception {}

class _Reason {}

void upload(int size) {
  if (size > 10) throw QuotaExceeded();
  if (size > 20) throw _Over();
  if (size > 30) throw _Refused();
  if (size < 0) throw _Broken();
  if (size == 0) throw _Reason();
}
''', []);
    });

    test('a private exception caught by its type in a part', () async {
      await expectReported(
        '''
part 'part.dart';

class _Stopped implements Exception {}

void stop() => throw _Stopped();
''',
        [],
        beside: {
          'lib/part.dart': '''
part of 'source.dart';

void guarded() {
  try {
    stop();
  } on _Stopped {
    return;
  }
}
''',
        },
      );
    });
  });
}
