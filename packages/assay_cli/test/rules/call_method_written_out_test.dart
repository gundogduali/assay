import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = CallMethodWrittenOut();

  /// The declarations the sources below call.
  const declarations = '''
class Doubler {
  int call(int value) => value * 2;
}

class Named {
  static int call(int value) => value;
}

class Holder {
  int Function(int) get call => (value) => value;
}

extension Calling on String {
  int call() => length;
}
''';

  /// Asserts that the rule reports [body], the body of a function after
  /// [declarations], exactly at the [occurrences] of `call`, counted from
  /// the first in [body].
  Future<void> expectReported(String body, List<int> occurrences) async {
    final source = '$declarations\n$body';
    expect(await violationsOf(rule, source), [
      for (final occurrence in occurrences)
        isViolationOf(
          rule.name,
          rangeOfText(
            source,
            'call',
            occurrence: 'call'.allMatches(declarations).length + occurrence,
          ),
        ),
    ]);
  }

  group('call_method_written_out declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'call_method_written_out');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Call the function directly');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('call_method_written_out reports', () {
    test('call on a function value, at the name call, with the message and '
        'the how-to-fix text of the rule', () async {
      const source = '''
int apply(int Function(int) twice) => twice.call(2);
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'call')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('call on a torn-off method, after a null check, on a function '
        'literal, on a field and with type arguments', () async {
      await expectReported(
        '''
class Button {
  Button(this.onTap);
  final void Function() onTap;
}

int run(
  Doubler doubler,
  int Function(int)? maybe,
  T Function<T>(T) same,
  Button button,
) {
  final torn = doubler.call;
  button.onTap.call();
  return torn.call(2) +
      maybe!.call(3) +
      ((int value) => value).call(4) +
      same.call<int>(5);
}
''',
        [1, 2, 3, 4, 5],
      );
    });
  });

  group('call_method_written_out is silent for', () {
    test('call after ?., in a cascade and as a tear-off', () async {
      await expectReported('''
void run(void Function()? maybe, Doubler doubler) {
  maybe?.call();
  doubler..call(1);
  final torn = doubler.call;
  torn(1);
}
''', []);
    });

    test('call on an object whose class declares it, which names what the '
        'object does', () async {
      await expectReported('''
int run(Doubler doubler) => doubler.call(1) + Doubler().call(2);
''', []);
    });

    test('call on a value of the type Function or dynamic', () async {
      await expectReported('''
void run(Function any, dynamic value) {
  any.call();
  value.call();
}
''', []);
    });

    test('a static call, a getter named call and a call of an '
        'extension', () async {
      await expectReported('''
int run(Holder holder) => Named.call(1) + holder.call(2) + 'text'.call();
''', []);
    });

    test('call on this and on super', () async {
      await expectReported('''
class Tripler extends Doubler {
  @override
  int call(int value) => super.call(value) + this.call(0) + value;
}
''', []);
    });
  });

  group("the fix of call_method_written_out in assay's engine", () {
    test('deletes .call and keeps the target and the arguments', () async {
      expect(
        await fixedSource(rule, '''
int run(int Function(int) twice, T Function<T>(T) same) =>
    twice.call(2) + ((int value) => value).call(3) + same.call<int>(4);
'''),
        '''
int run(int Function(int) twice, T Function<T>(T) same) =>
    twice(2) + ((int value) => value)(3) + same<int>(4);
''',
      );
    });

    test('is not offered where a comment stands before the name', () async {
      const source = '''
int run(int Function(int) twice) => twice. /* the function */ call(2);
''';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
