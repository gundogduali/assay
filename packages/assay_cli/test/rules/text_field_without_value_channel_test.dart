import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A widget whose `build` returns a column of [fields].
String formOf(String fields, {String declarations = ''}) =>
    '''
import 'package:flutter/material.dart';

class Signup extends StatelessWidget {
  const Signup({super.key, required this.name, required this.editable});

  final TextEditingController name;

  final bool editable;

  @override
  Widget build(BuildContext context) {
    final key = GlobalKey<State<StatefulWidget>>();
    return Column(
      children: [
$fields
      ],
    );
  }
}

void keep(String? text) {}

String? check(String? text) => null;

$declarations
''';

void main() {
  const rule = TextFieldWithoutValueChannel();

  /// A violation that covers [text] within [inside] of the form of
  /// [fields].
  Matcher reportedAt(String fields, String text, {String? inside}) =>
      isViolationOf(
        rule.name,
        rangeOfText(formOf(fields), text, inside: inside),
      );

  group('text_field_without_value_channel declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is '
        'recommended, without a fix, with the rule parameter '
        'value_arguments', () {
      expect(rule.name, 'text_field_without_value_channel');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own.map((parameter) => parameter.name), [
        'value_arguments',
      ]);
      expect(TextFieldWithoutValueChannel.valueArguments.defaultValue, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('text_field_without_value_channel reports', () {
    test('a TextField without a controller or a callback, at the name of '
        'its constructor, with the message and the how-to-fix text of the '
        'rule', () async {
      const fields = '        TextField(),';
      final violations = await violationsOf(rule, formOf(fields));

      expect(violations, [reportedAt(fields, 'TextField')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a TextFormField with an initial value only, a field whose '
        'controller and callbacks are the literal null, one with only '
        'onEditingComplete or a focus node, readOnly: false and enabled: '
        'true, and a key that is no GlobalKey', () async {
      const fields = '''
        TextFormField(initialValue: 'a'),
        TextField(controller: null, onChanged: null),
        TextField(onEditingComplete: () {}),
        TextField(readOnly: false, enabled: true),
        TextFormField(key: const ValueKey('b')),
''';

      expect(await violationsOf(rule, formOf(fields)), [
        reportedAt(fields, 'TextFormField'),
        reportedAt(fields, 'TextField', inside: 'TextField(controller'),
        reportedAt(fields, 'TextField', inside: 'TextField(onEditing'),
        reportedAt(fields, 'TextField', inside: 'TextField(readOnly'),
        reportedAt(fields, 'TextFormField', inside: 'TextFormField(key'),
      ]);
    });
  });

  group('text_field_without_value_channel does not report', () {
    test('a field with a controller, onChanged, onSubmitted, '
        'onFieldSubmitted, onSaved, a validator or onTap', () async {
      expect(
        await violationsOf(
          rule,
          formOf('''
        TextField(controller: name),
        TextField(onChanged: keep),
        TextField(onSubmitted: keep),
        TextFormField(onFieldSubmitted: keep),
        TextFormField(onSaved: keep),
        TextFormField(validator: check),
        TextField(onTap: () {}),
'''),
        ),
        isEmpty,
      );
    });

    test('a field that takes no text: readOnly other than false, enabled '
        'other than true', () async {
      expect(
        await violationsOf(
          rule,
          formOf('''
        TextField(readOnly: true),
        TextField(readOnly: !editable),
        TextFormField(enabled: false),
        TextField(enabled: editable),
'''),
        ),
        isEmpty,
      );
    });

    test('a form field read through its GlobalKey', () async {
      expect(
        await violationsOf(rule, formOf('        TextFormField(key: key),')),
        isEmpty,
      );
    });

    test('a field with an argument that value_arguments names', () async {
      expect(
        await violationsOf(
          rule,
          formOf('        TextField(focusNode: FocusNode()),'),
          parameters: {
            'value_arguments': ['focusNode'],
          },
        ),
        isEmpty,
      );
    });

    test('a widget of a class of the project that extends TextField, which '
        'may read the text itself', () async {
      expect(
        await violationsOf(
          rule,
          formOf(
            '        Search(),',
            declarations: '''
class Search extends TextField {
  const Search({super.key});
}
''',
          ),
        ),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
class TextField {
  const TextField();
}

const field = TextField();
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });
}
