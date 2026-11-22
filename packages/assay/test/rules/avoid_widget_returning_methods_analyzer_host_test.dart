import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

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

/// The analyzer-host tests of `avoid_widget_returning_methods`. They state
/// the same places as the own-harness tests in
/// `avoid_widget_returning_methods_test.dart`; the two files are kept in step.
void main() {
  const rule = AvoidWidgetReturningMethods();

  /// The range of [name], the name of a method, which starts at [column] of
  /// line [line] of a source.
  ViolationRange inSource(int line, int column, String name) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + name.length,
  );

  /// The range of [name], the name of a method, which starts at [column] of
  /// line [line] of the members given to [stateWith].
  ViolationRange at(int line, int column, String name) =>
      inSource(linesBefore + line, column, name);

  /// Asserts that the rule reports a State with the members [members] at
  /// exactly [places].
  Future<void> expectViolations(String members, List<ViolationRange> places) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(stateWith(members), places),
      );

  group('avoid_widget_returning_methods reports in the analyzer host', () {
    test('a method of a State that returns a widget, at its name, at info '
        'severity, with the message and the how-to-fix text of the '
        'rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          stateWith('''
  @override
  Widget build(BuildContext context) => Column(children: [_header()]);

  Widget _header() => const Text('Orders');
'''),
          [at(4, 10, '_header')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('a getter, a method that returns a subtype of Widget, one that '
        'returns a nullable widget, and a public one with a block '
        'body', () async {
      await expectViolations(
        '''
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
''',
        [
          at(6, 14, 'title'),
          at(8, 8, 'label'),
          at(10, 11, '_icon'),
          at(12, 10, 'buildFooter'),
        ],
      );
    });

    test('a method of a StatelessWidget, of a StatefulWidget and of a mixin '
        'on State', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(
          '''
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
''',
          [
            inSource(9, 10, '_text'),
            inSource(15, 10, 'placeholder'),
            inSource(22, 10, 'spinner'),
          ],
        ),
      );
    });

    test('a method that a builder callback calls', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) => ListView.builder(
    itemBuilder: (context, index) => _item(context, index),
  );

  Widget _item(BuildContext context, int index) => const SizedBox();
''',
        [at(6, 10, '_item')],
      );
    });

    test('a method that only a documentation comment names', () async {
      await expectViolations(
        '''
  /// Shows [_header] alone.
  @override
  Widget build(BuildContext context) => _header();

  Widget _header() => const SizedBox();
''',
        [at(5, 10, '_header')],
      );
    });
  });

  group(
    'avoid_widget_returning_methods does not report in the analyzer host',
    () {
      test(
        'the build method itself, also one that overrides nothing',
        () async {
          await inAnalyzerHost(
            rule,
            (host) => host.assertViolations('''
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
''', const []),
          );
        },
      );

      test('a method that overrides one of a superclass or of an interface, '
          'with the annotation or without, and a method with no '
          'body', () async {
        await inAnalyzerHost(
          rule,
          (host) => host.assertViolations('''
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
''', const []),
        );
      });

      test('a method that is passed as a builder callback', () async {
        await expectViolations('''
  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListView.builder(itemBuilder: _item),
      Builder(builder: this._body),
    ],
  );

  Widget? _item(BuildContext context, int index) => null;

  Widget _body(BuildContext context) => const SizedBox();
''', const []);
      });

      test('a builder callback that is a function literal, and a function '
          'declared inside build', () async {
        await expectViolations('''
  @override
  Widget build(BuildContext context) {
    Widget row(int index) => const SizedBox();
    return ListView.builder(itemBuilder: (context, index) => row(index));
  }
''', const []);
      });

      test('a static method that returns a widget', () async {
        await expectViolations('''
  static Widget wrapped() => const Page();

  @override
  Widget build(BuildContext context) => const SizedBox();
''', const []);
      });

      test('a method that returns a list of widgets, a future of a widget, a '
          'builder or no widget at all', () async {
        await expectViolations('''
  @override
  Widget build(BuildContext context) => Column(children: _rows());

  List<Widget> _rows() => const [];

  Future<Widget> later() async => const SizedBox();

  WidgetBuilder builder() =>
      (context) => const SizedBox();

  String title() => 'Orders';
''', const []);
      });

      test('a method of a class that is neither a widget nor a State, a '
          'function, and a method of an extension', () async {
        await inAnalyzerHost(
          rule,
          (host) => host.assertViolations('''
import 'package:flutter/widgets.dart';

class Pages {
  Widget home() => const SizedBox();
}

Widget makeHome() => const SizedBox();

extension Padded on State<StatefulWidget> {
  Widget padded() => const SizedBox();
}
''', const []),
        );
      });

      test('anything in a package that does not use Flutter', () async {
        await inAnalyzerHost(
          rule,
          against: const ResolvedAgainst(usesFlutter: false),
          (host) => host.assertViolations('''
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
''', const []),
        );
      });
    },
  );
}
