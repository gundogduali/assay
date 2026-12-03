import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A widget of Flutter whose `build` returns a column of [children], with
/// the strings `name` and `title` and the list of strings `names` at hand.
String widgetOf(String children) =>
    '''
import 'package:flutter/material.dart';

class Card extends StatelessWidget {
  const Card({super.key, required this.name, required this.title});

  final String name;

  final String title;

  static const names = ['Ada', 'Grace'];

  @override
  Widget build(BuildContext context) => Column(
    children: [
$children
    ],
  );
}
''';

void main() {
  const rule = SubstringOfDisplayText();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('substring_of_display_text declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'substring_of_display_text');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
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

  group('substring_of_display_text reports', () {
    test('a substring that a Text shows, at the call, with the message and '
        'the how-to-fix text of the rule', () async {
      final source = widgetOf('      Text(title.substring(0, 20)),');
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'title.substring(0, 20)')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('an index read of a string that a Text shows, with a message and a '
        'how-to-fix text of its own', () async {
      final source = widgetOf('      Text(name[0]),');
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'name[0]')),
      ]);
      expect(
        violations.single.message,
        'This index reads one UTF-16 code unit of text shown on screen, '
        'which can be half an emoji or a letter without its combining mark.',
      );
      expect(
        violations.single.howToFix,
        "Read the text by characters, such as 'name.characters.first'; "
        "Flutter's widgets library exports package:characters.",
      );
    });

    test('a cut in a string interpolation, also in adjacent strings, an '
        'operand of a +, a cut through toUpperCase and trim, and the text '
        'of a SelectableText and a TextSpan', () async {
      final source = widgetOf(r'''
      Text('${title.substring(0, 20)}...'),
      Text('Hello ' '${name[0]}.'),
      Text(name[0] + title),
      Text(name[1].toUpperCase()),
      Text((title.substring(2)).trim()),
      SelectableText(title.substring(3)),
      SelectableText.rich(TextSpan(text: name[2])),''');
      Matcher at(String cut, {int occurrence = 0}) => isViolationOf(
        rule.name,
        rangeOfText(source, cut, occurrence: occurrence),
      );

      expect(await violationsOf(rule, source), [
        at('title.substring(0, 20)'),
        at('name[0]'),
        at('name[0]', occurrence: 1),
        at('name[1]'),
        at('title.substring(2)'),
        at('title.substring(3)'),
        at('name[2]'),
      ]);
    });

    test('a cut in either branch of a conditional that is the text shown, or '
        'a value of it, and a cut of the text of a string', () async {
      final source = widgetOf(r'''
      Text(title.length > 20 ? '${title.substring(0, 20)}...' : title),
      Text(name.isEmpty ? '' : name[0]),
      Text('${name.isEmpty ? '?' : name[1]}.'),
      Text(name.toString().substring(0, 2)),''');

      await expectReported(source, [
        'title.substring(0, 20)',
        'name[0]',
        'name[1]',
        'name.toString().substring(0, 2)',
      ]);
    });
  });

  group('substring_of_display_text does not report', () {
    test('a whole string, a cut that goes elsewhere first, an element of a '
        'list, and a cut given as anything but the text shown', () async {
      await expectReported(
        widgetOf('''
      Text(name),
      Text(title.substring(0, 3).length.toString()),
      Text(names[0]),
      Text(title, key: ValueKey(title.substring(1))),
      SelectableText.rich(TextSpan(text: title, semanticsLabel: name[0])),'''),
        [],
      );
    });

    test(
      'a cut at computed places alone, such as the ends of a selection',
      () async {
        await expectReported(
          widgetOf('''
      Text(title.substring(name.length)),
      Text(title.substring(title.length - 3, title.length)),
      Text(title[name.length]),'''),
          [],
        );
      },
    );

    test('a cut of the text of a number, a date, a duration or a bool of '
        'dart:core, which is written in ASCII alone', () async {
      await expectReported(
        widgetOf('''
      Text(DateTime.now().toIso8601String().substring(0, 10)),
      Text(DateTime.now().toString().substring(11, 16)),
      Text(names.length.toString()[0]),
      Text((2.5).toStringAsFixed(1).substring(0, 1)),
      Text(const Duration(seconds: 90).toString().substring(2)),
      Text(name.isEmpty.toString()[0]),'''),
        [],
      );
    });

    test('a cut kept in a local before it is shown', () async {
      await expectReported('''
import 'package:flutter/widgets.dart';

Widget initial(String name) {
  final first = name.substring(0, 1);
  return Text(first);
}
''', []);
    });
  });

  group("substring_of_display_text, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final source = widgetOf('''
      // The code is made of ASCII letters alone.
      // ignore: substring_of_display_text
      Text(title.substring(0, 4)),
      Text(title.substring(0, 5)),''');
      await expectReported(source, ['title.substring(0, 5)']);
    });
  });
}
