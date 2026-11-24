import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = StringifiedAsyncValue();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'stringified_async_value',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('stringified_async_value declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'stringified_async_value');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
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

  group('stringified_async_value reports', () {
    test('an interpolated stream, with the message and the how-to-fix text '
        'of the rule', () async {
      final violations = await violationsOf(rule, r'''
String shown(Stream<int> counts) => 'Counts: $counts';
''');

      expect(violations, [reportedAt(1, 47, 'counts')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('toString of a future, of a nullable stream and of a subtype of a '
        'future, and a future interpolated in the initializer of a field '
        'or of a variable of the library', () async {
      final violations = await violationsOf(rule, r'''
import 'dart:async';

Future<int> load() async => 1;

final shownLoad = 'Loading ${load()}';

class Page {
  final String title = 'Page ${Future.value(1)}';
}

void run(Stream<int>? counts, Completer<int> done) {
  print(load().toString());
  print(counts?.toString());
  print(done.future.toString());
}
''');

      expect(violations, [
        reportedAt(5, 30, 'load()'),
        reportedAt(8, 32, 'Future.value(1)'),
        reportedAt(12, 9, 'load().toString()'),
        reportedAt(13, 9, 'counts?.toString()'),
        reportedAt(14, 9, 'done.future.toString()'),
      ]);
    });
  });

  group('stringified_async_value does not report', () {
    test("a future interpolated in a function body, which the SDK's lints "
        'of unawaited and discarded futures report', () async {
      final violations = await violationsOf(rule, r'''
Future<int> load() async => 1;

String shown(Future<int> pending) => 'Pending: $pending';

Future<void> run() async {
  // The SDK's lint of unawaited futures reports this one.
  // ignore: unawaited_futures
  print('Loading ${load()}');
}
''');

      expect(violations, isEmpty);
    });

    test('the value a future or a stream gives, a value of FutureOr or of '
        'dynamic, and the text of a subscription', () async {
      final violations = await violationsOf(rule, r'''
import 'dart:async';

Future<String> run(
  Future<int> pending,
  Stream<int> counts,
  FutureOr<int> either,
  dynamic raw,
  StreamSubscription<int> subscription,
) async {
  final value = await pending;
  final first = await counts.first;
  return '$value $first $either $raw $subscription ${raw.toString()}';
}
''');

      expect(violations, isEmpty);
    });
  });

  group("stringified_async_value, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, r'''
String shown(Stream<int> first, Stream<int> second) {
  // The log of streams shows their kind on purpose.
  // ignore: stringified_async_value
  final one = '$first';
  return '$one $second';
}
''');

      expect(violations, [reportedAt(5, 17, 'second')]);
    });
  });
}
