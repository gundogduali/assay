import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A form whose state holds the controller `_amount` and runs [body] as
/// the body of a method of its own, with [fields] among the children its
/// `build` returns.
String formOf({String body = '', String fields = ''}) =>
    '''
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class Order extends StatefulWidget {
  const Order({super.key, required this.note});

  final TextEditingController note;

  @override
  State<Order> createState() => _OrderState();
}

class _OrderState extends State<Order> {
  final _amount = TextEditingController();

  num total = 0;

  void read() {
$body
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
$fields
    ],
  );
}
''';

void main() {
  const rule = ParseOfUserInput();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('parse_of_user_input declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'parse_of_user_input');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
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

  group('parse_of_user_input reports', () {
    test('an int.parse of the text of a controller, at the call, with the '
        'message and the how-to-fix text of the rule', () async {
      final source = formOf(body: '    total = int.parse(_amount.text);');
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'int.parse(_amount.text)'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('double.parse, num.parse and DateTime.parse of the text of a '
        'controller, read through a property, trimmed, or kept in a local '
        'variable, and a parse in a try that catches only a '
        'StateError', () async {
      await expectReported(
        formOf(
          body: '''
    total = double.parse(widget.note.text.trim());
    final typed = _amount.text;
    final kept = typed;
    total = num.parse(kept);
    print(DateTime.parse(_amount.text));
    try {
      total = int.parse(typed);
    } on StateError {
      total = 0;
    }
''',
        ),
        [
          'double.parse(widget.note.text.trim())',
          'num.parse(kept)',
          'DateTime.parse(_amount.text)',
          'int.parse(typed)',
        ],
      );
    });

    test('the parameter of onChanged and onSubmitted of a TextField and of a '
        'CupertinoTextField, of onFieldSubmitted and of a validator of a '
        'TextFormField, also through a ! or a ??', () async {
      await expectReported(
        formOf(
          fields: '''
      TextField(onChanged: (text) => total = int.parse(text)),
      TextField(onSubmitted: (text) {
        setState(() => total = double.parse(text));
      }),
      CupertinoTextField(onChanged: (value) => total = num.parse(value)),
      TextFormField(
        onFieldSubmitted: (text) => total = int.parse(text.trimLeft()),
        validator: (value) => int.parse(value!) > 0 ? null : 'Too low',
      ),
      TextFormField(
        validator: (value) => double.parse(value ?? '') > 0 ? null : 'Low',
      ),
''',
        ),
        [
          'int.parse(text)',
          'double.parse(text)',
          'num.parse(value)',
          'int.parse(text.trimLeft())',
          'int.parse(value!)',
          "double.parse(value ?? '')",
        ],
      );
    });

    test('a parse of text checked before with tryParse of another class, of '
        'other text, or without leaving where it gave null', () async {
      final source = formOf(
        body: '''
    if (double.tryParse(_amount.text) == null) return;
    total = int.parse(_amount.text);
    if (int.tryParse(widget.note.text) == null) return;
    total = int.parse(_amount.text.trim());
    if (num.tryParse(widget.note.text) == null) print('Not a number');
    total = num.parse(widget.note.text);
''',
      );
      await expectReported(source, [
        'int.parse(_amount.text)',
        'int.parse(_amount.text.trim())',
        'num.parse(widget.note.text)',
      ]);
    });
  });

  group('parse_of_user_input does not report', () {
    test('tryParse, and a parse in a try that catches a FormatException, an '
        'Exception or everything', () async {
      await expectReported(
        formOf(
          body: '''
    total = int.tryParse(_amount.text) ?? 0;
    try {
      total = int.parse(_amount.text);
    } on FormatException {
      total = 0;
    }
    try {
      total = double.parse(_amount.text);
    } on Exception catch (error) {
      print(error);
    }
    try {
      total = num.parse(_amount.text);
    } catch (error) {
      print(error);
    }
    try {
      total = int.parse(_amount.text);
    } on Object {
      total = 0;
    }
''',
        ),
        [],
      );
    });

    test('a parse of other text, the parameter of onSaved, of a callback of '
        'another widget and of a callback assigned to, and a local variable '
        'assigned again', () async {
      await expectReported(
        formOf(
          body: '''
    total = int.parse('12');
    var typed = _amount.text;
    typed = '0';
    total = int.parse(typed);
''',
          fields: r'''
      TextFormField(onSaved: (value) => total = int.parse(value!)),
      Builder(builder: (context) => Text('${int.parse('3')}')),
      TextField(
        onChanged: (text) {
          text = text.isEmpty ? '0' : text;
          total = int.parse(text);
        },
      ),
''',
        ),
        [],
      );
    });

    test('a parse of text that tryParse of the same class has checked '
        'before, leaving where it gave null', () async {
      await expectReported(
        formOf(
          body: '''
    if (int.tryParse(_amount.text) == null) return;
    total = int.parse(_amount.text);
''',
          fields: '''
      TextFormField(
        validator: (value) {
          if (value == null || double.tryParse(value) == null) {
            return 'Not a number';
          }
          total = double.parse(value);
          return null;
        },
      ),
      TextField(
        onSubmitted: (text) {
          if (num.tryParse(text) != null) total = num.parse(text);
        },
      ),
''',
        ),
        [],
      );
    });
  });

  group("parse_of_user_input, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final source = formOf(
        body: '''
    // The field takes digits only.
    // ignore: parse_of_user_input
    total = int.parse(_amount.text);
    total = int.parse(_amount.text);
''',
      );
      expect(await violationsOf(rule, source), [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'int.parse(_amount.text)', occurrence: 1),
        ),
      ]);
    });
  });
}
