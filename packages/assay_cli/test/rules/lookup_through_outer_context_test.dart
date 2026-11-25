import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A page whose `build` returns [built], with a provider, an extension that
/// reads a provided value and an inherited widget of its own beside it.
String pageBuilding(String built) =>
    '''
import 'package:flutter/material.dart';

class Counter {}

class CounterProvider<T> extends StatelessWidget {
  const CounterProvider({super.key, required this.create, required this.child});

  final T Function(BuildContext context) create;
  final Widget child;

  static T of<T>(BuildContext context) => throw UnimplementedError();

  @override
  Widget build(BuildContext context) => child;
}

class Shade extends InheritedWidget {
  const Shade({super.key, required super.child});

  @override
  bool updateShouldNotify(Shade oldWidget) => false;
}

extension Reading on BuildContext {
  T read<T>() => throw UnimplementedError();
}

class Page extends StatelessWidget {
  const Page({super.key});

  @override
  Widget build(BuildContext context) => $built;
}
''';

void main() {
  const rule = LookupThroughOuterContext();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places,
  ) async {
    expect(await violationsOf(rule, source), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('lookup_through_outer_context declares', () {
    test('that it is a blocking Flutter rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'lookup_through_outer_context');
      expect(rule.tier, Tier.blocking);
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

  group('lookup_through_outer_context reports', () {
    test(
      'Scaffold.of through the context of build inside the Scaffold it '
      'builds, at the lookup, with a message that names the widget',
      () async {
        final source = pageBuilding('''
Scaffold(
        body: GestureDetector(
          onTap: () => Scaffold.of(context).openDrawer(),
        ),
      )''');
        final violations = await violationsOf(rule, source);

        expect(violations, [
          isViolationOf(rule.name, rangeOfText(source, 'Scaffold.of(context)')),
        ]);
        expect(
          violations.single.message,
          "This looks up through a context that is above the 'Scaffold' built "
          'around it, so the lookup does not find that one.',
        );
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test('a provided value read through an extension and through of, an '
        'exact-type lookup, a Theme that is not made from the context, and a '
        'builder that does not use its own context', () async {
      await expectReported(
        pageBuilding(r'''
CounterProvider<Counter>(
        create: (_) => Counter(),
        child: Shade(
          child: Theme(
            data: ThemeData.dark(),
            child: Builder(
              builder: (inner) {
                context.read<Counter>();
                CounterProvider.of<Counter>(context);
                context.dependOnInheritedWidgetOfExactType<Shade>();
                return Text('${Theme.of(context)}');
              },
            ),
          ),
        ),
      )'''),
        [
          ('context.read<Counter>()', 'context.read<Counter>()'),
          (
            'CounterProvider.of<Counter>(context)',
            'CounterProvider.of<Counter>(context)',
          ),
          (
            'context.dependOnInheritedWidgetOfExactType<Shade>()',
            'context.dependOnInheritedWidgetOfExactType<Shade>()',
          ),
          ('Theme.of(context)', r"Text('${Theme.of(context)"),
        ],
      );
    });

    test('the context of a State inside a widget its build makes', () async {
      const source = '''
import 'package:flutter/material.dart';

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  @override
  Widget build(BuildContext _) => Scaffold(
    body: GestureDetector(onTap: () => Scaffold.of(context).openDrawer()),
  );
}
''';
      await expectReported(source, [
        ('Scaffold.of(context)', 'Scaffold.of(context)'),
      ]);
    });
  });

  group('lookup_through_outer_context is silent for', () {
    test('a lookup through the context of a builder inside the widget, of '
        'another widget than the one built, and in an argument that holds '
        'no widgets', () async {
      await expectReported(
        pageBuilding(r'''
Scaffold(
        body: Builder(
          builder: (inner) => GestureDetector(
            onTap: () => Scaffold.of(inner).openDrawer(),
            child: Text('${Theme.of(context)} ${Scaffold.maybeOf(inner)}'),
          ),
        ),
      )'''),
        [],
      );
      await expectReported(
        pageBuilding(r'''
CounterProvider<Counter>(
        create: (_) => Counter(),
        child: Text('${context.read<String>()}'),
      )'''),
        [],
      );
    });

    test('a widget made from what the context sees, and a provider whose '
        'create reads through the outer context', () async {
      await expectReported(
        pageBuilding(r'''
Theme(
        data: Theme.of(context).copyWith(),
        child: Text('${Theme.of(context)}'),
      )'''),
        [],
      );
      await expectReported(
        pageBuilding('''
CounterProvider<Counter>(
        create: (_) => context.read<Counter>(),
        child: const Text('x'),
      )'''),
        [],
      );
    });

    test('a lookup above the widget, and a context held in a local', () async {
      await expectReported(
        pageBuilding(r'''
Builder(
        builder: (_) {
          final page = context;
          final theme = Theme.of(context);
          return Theme(
            data: ThemeData.dark(),
            child: Text('$theme ${Theme.of(page)}'),
          );
        },
      )'''),
        [],
      );
    });
  });
}
