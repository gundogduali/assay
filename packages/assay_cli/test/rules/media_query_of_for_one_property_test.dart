import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A widget whose `build` holds [statements] before it returns a text.
String screenThatBuilds(String statements) =>
    '''
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart' as widgets;

class Banner extends StatelessWidget {
  const Banner({super.key});

  @override
  Widget build(BuildContext context) {
$statements
    return Text('banner');
  }
}
''';

void main() {
  const rule = MediaQueryOfForOneProperty();

  /// A violation that covers [text] in the build that holds [statements].
  Matcher reportedAt(String statements, String text) =>
      isViolationOf(rule.name, rangeOfText(screenThatBuilds(statements), text));

  group('media_query_of_for_one_property declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'media_query_of_for_one_property');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Call the method of the property');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('media_query_of_for_one_property reports', () {
    test('MediaQuery.of(context).size, at the whole read, with the message '
        'and the how-to-fix text of the rule', () async {
      const statements = '    final width = MediaQuery.of(context).size.width;';
      final violations = await violationsOf(rule, screenThatBuilds(statements));

      expect(violations, [
        reportedAt(statements, 'MediaQuery.of(context).size'),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('maybeOf with ?. for the maybe method, another property, and '
        'MediaQuery under an import prefix', () async {
      const statements = r'''
    final size = MediaQuery.maybeOf(context)?.size;
    final padding = MediaQuery.of(context).padding;
    final ratio = widgets.MediaQuery.of(context).devicePixelRatio;
    debugPrint('$size $padding $ratio');''';

      expect(await violationsOf(rule, screenThatBuilds(statements)), [
        reportedAt(statements, 'MediaQuery.maybeOf(context)?.size'),
        reportedAt(statements, 'MediaQuery.of(context).padding'),
        reportedAt(
          statements,
          'widgets.MediaQuery.of(context).devicePixelRatio',
        ),
      ]);
    });
  });

  group('media_query_of_for_one_property does not report', () {
    test('a property for which MediaQuery has no method of its own, and the '
        'whole media query kept for more than one property', () async {
      expect(
        await violationsOf(
          rule,
          screenThatBuilds(r'''
    final orientation = MediaQuery.of(context).orientation;
    final query = MediaQuery.of(context);
    debugPrint('$orientation ${query.size} ${query.padding}');'''),
        ),
        isEmpty,
      );
    });

    test('the dedicated methods themselves, and maybeOf read with a plain '
        'dot after a null test', () async {
      expect(
        await violationsOf(
          rule,
          screenThatBuilds(r'''
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.maybePaddingOf(context);
    final query = MediaQuery.maybeOf(context);
    debugPrint('$size $padding ${query?.size}');'''),
        ),
        isEmpty,
      );
    });

    test(
      'an of of another class that has a property of the same name',
      () async {
        expect(
          await violationsOf(rule, '''
import 'package:flutter/material.dart';

class Screen {
  const Screen(this.size);

  final int size;

  static Screen of(BuildContext context) => const Screen(1);

  static int sizeOf(BuildContext context) => 1;
}

int width(BuildContext context) => Screen.of(context).size;
'''),
          isEmpty,
        );
      },
    );

    test('anything in a package that does not use Flutter', () async {
      final violations = await violationsOf(rule, '''
class MediaQuery {
  const MediaQuery(this.size);

  final int size;

  static MediaQuery of(Object context) => const MediaQuery(1);

  static int sizeOf(Object context) => 1;
}

int width(Object context) => MediaQuery.of(context).size;
''', placed: const Placed(usesFlutter: false));

      expect(violations, isEmpty);
    });
  });

  group("the fix of media_query_of_for_one_property in assay's engine", () {
    test('calls the method of the property, keeping the import prefix and '
        'the argument', () async {
      expect(
        await fixedSource(
          rule,
          screenThatBuilds(r'''
    final width = MediaQuery.of(context).size.width;
    final size = MediaQuery.maybeOf(context)?.size;
    final ratio = widgets.MediaQuery.of(context).devicePixelRatio;
    debugPrint('$width $size $ratio');'''),
        ),
        screenThatBuilds(r'''
    final width = MediaQuery.sizeOf(context).width;
    final size = MediaQuery.maybeSizeOf(context);
    final ratio = widgets.MediaQuery.devicePixelRatioOf(context);
    debugPrint('$width $size $ratio');'''),
      );
    });
  });
}
