import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

/// A widget and its State, with [members] as the members of the State. The
/// first line of [members] is line 11 of the source.
String stateWith(String members) =>
    '''
import 'package:flutter/material.dart';

class Page extends StatefulWidget {
  const Page({super.key});

  @override
  State<Page> createState() => PageState();
}

class PageState extends State<Page> {
$members
}
''';

/// The number of lines of [stateWith] before the members it is given.
const linesBefore = 10;

void main() {
  const rule = AvoidWidgetReturningMethods();

  /// A violation that covers [name], the name of a method, which starts at
  /// [column] of line [line] of a source.
  Matcher reportedInSource(int line, int column, String name) => isViolationOf(
    'avoid_widget_returning_methods',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + name.length,
    ),
  );

  /// A violation that covers [name], the name of a method, which starts at
  /// [column] of line [line] of the members given to [stateWith].
  Matcher reportedAt(int line, int column, String name) =>
      reportedInSource(linesBefore + line, column, name);

  /// The violations of the rule in a State with the members [members].
  Future<List<Object>> violationsIn(String members) =>
      violationsOf(rule, stateWith(members));

  group('avoid_widget_returning_methods declares', () {
    test('that it is an advisory Flutter rule', () {
      expect(rule.name, 'avoid_widget_returning_methods');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
    });

    test('no rule parameters beyond the common two', () {
      expect(rule.parameterSchema.own, isEmpty);
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude'],
      );
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(
        rule.documentationAddress.pathSegments.last,
        'avoid_widget_returning_methods',
      );
    });
  });

  group('avoid_widget_returning_methods reports', () {
    test('a method of a State that returns a widget, at its name, with the '
        'message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(
        rule,
        stateWith('''
  @override
  Widget build(BuildContext context) => Column(children: [_header()]);

  Widget _header() => const Text('Orders');
'''),
      );

      expect(violations, [reportedAt(4, 10, '_header')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a getter, a method that returns a subtype of Widget, one that '
        'returns a nullable widget, and a public one with a block '
        'body', () async {
      expect(
        await violationsIn('''
  @override
  Widget build(BuildContext context) => Column(
    children: [title, label('a'), _icon() ?? title, buildFooter(context)],
  );

  Widget get title => const Text('Orders');

  Text label(String text) => Text(text);

  Widget? _icon() => null;

  Widget buildFooter(BuildContext context) {
    return const SizedBox();
  }
'''),
        [
          reportedAt(6, 14, 'title'),
          reportedAt(8, 8, 'label'),
          reportedAt(10, 11, '_icon'),
          reportedAt(12, 10, 'buildFooter'),
        ],
      );
    });

    test('a method of a StatelessWidget, of a StatefulWidget and of a mixin '
        'on State', () async {
      expect(
        await violationsOf(rule, '''
import 'package:flutter/widgets.dart';

class Label extends StatelessWidget {
  const Label({super.key});

  @override
  Widget build(BuildContext context) => _text();

  Widget _text() => const Text('a');
}

class Page extends StatefulWidget {
  const Page({super.key});

  Widget placeholder() => const SizedBox();

  @override
  State<Page> createState() => PageState();
}

mixin Loading<T extends StatefulWidget> on State<T> {
  Widget spinner() => const SizedBox();
}

class PageState extends State<Page> with Loading<Page> {
  @override
  Widget build(BuildContext context) => spinner();
}
'''),
        [
          reportedInSource(9, 10, '_text'),
          reportedInSource(15, 10, 'placeholder'),
          reportedInSource(22, 10, 'spinner'),
        ],
      );
    });

    test('a method that a builder callback calls', () async {
      expect(
        await violationsIn('''
  @override
  Widget build(BuildContext context) => ListView.builder(
    itemBuilder: (context, index) => _item(context, index),
  );

  Widget _item(BuildContext context, int index) => const SizedBox();
'''),
        [reportedAt(6, 10, '_item')],
      );
    });

    test('a method that only a documentation comment names', () async {
      expect(
        await violationsIn('''
  /// Shows [_header] alone.
  @override
  Widget build(BuildContext context) => _header();

  Widget _header() => const SizedBox();
'''),
        [reportedAt(5, 10, '_header')],
      );
    });
  });

  group('avoid_widget_returning_methods does not report', () {
    test('the build method itself, also one that overrides nothing', () async {
      expect(
        await violationsOf(rule, '''
import 'package:flutter/widgets.dart';

class Label extends StatelessWidget {
  const Label({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox();
}

class Page extends StatefulWidget {
  const Page({super.key});

  @override
  State<Page> createState() => PageState();
}

class PageState extends State<Page> {
  @override
  Widget build(BuildContext context) => const SizedBox();
}

abstract class ScopedWidget extends StatefulWidget {
  const ScopedWidget({super.key});

  Widget build(BuildContext context, Object scope) => const SizedBox();
}
'''),
        isEmpty,
      );
    });

    test('a method that overrides one of a superclass or of an interface, '
        'with the annotation or without, and a method with no '
        'body', () async {
      expect(
        await violationsOf(rule, '''
import 'package:flutter/widgets.dart';

abstract class Section extends StatelessWidget {
  const Section({super.key});

  Widget buildBody(BuildContext context);

  @override
  Widget build(BuildContext context) => buildBody(context);
}

class Orders extends Section {
  const Orders({super.key});

  @override
  Widget buildBody(BuildContext context) => const SizedBox();
}

abstract interface class Titled {
  Widget get title;
}

class Heading extends StatelessWidget implements Titled {
  const Heading({super.key});

  Widget get title => const Text('Orders');

  @override
  Widget build(BuildContext context) => title;
}
'''),
        isEmpty,
      );
    });

    test('a method that is passed as a builder callback', () async {
      expect(
        await violationsIn('''
  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListView.builder(itemBuilder: _item),
      Builder(builder: this._body),
    ],
  );

  Widget? _item(BuildContext context, int index) => null;

  Widget _body(BuildContext context) => const SizedBox();
'''),
        isEmpty,
      );
    });

    test('a builder callback that is a function literal, and a function '
        'declared inside build', () async {
      expect(
        await violationsIn('''
  @override
  Widget build(BuildContext context) {
    Widget row(int index) => const SizedBox();
    return ListView.builder(itemBuilder: (context, index) => row(index));
  }
'''),
        isEmpty,
      );
    });

    test('a static method that returns a widget', () async {
      expect(
        await violationsIn('''
  static Widget wrapped() => const Page();

  @override
  Widget build(BuildContext context) => const SizedBox();
'''),
        isEmpty,
      );
    });

    test('a method that returns a list of widgets, a future of a widget, a '
        'builder or no widget at all', () async {
      expect(
        await violationsIn('''
  @override
  Widget build(BuildContext context) => Column(children: _rows());

  List<Widget> _rows() => const [];

  Future<Widget> later() async => const SizedBox();

  WidgetBuilder builder() =>
      (context) => const SizedBox();

  String title() => 'Orders';
'''),
        isEmpty,
      );
    });

    test('a method of a class that is neither a widget nor a State, a '
        'function, and a method of an extension', () async {
      expect(
        await violationsOf(rule, '''
import 'package:flutter/widgets.dart';

class Pages {
  Widget home() => const SizedBox();
}

Widget makeHome() => const SizedBox();

extension Padded on State<StatefulWidget> {
  Widget padded() => const SizedBox();
}
'''),
        isEmpty,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
class Widget {
  const Widget();
}

class BuildContext {}

abstract class StatelessWidget extends Widget {
  const StatelessWidget();

  Widget build(BuildContext context);
}

class Label extends StatelessWidget {
  const Label();

  @override
  Widget build(BuildContext context) => _text();

  Widget _text() => const Widget();
}
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });
}
