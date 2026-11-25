import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// A stateless widget named [name] that shows its name.
String statelessNamed(String name) =>
    '''
class $name extends StatelessWidget {
  const $name({super.key});

  @override
  Widget build(BuildContext context) => const Text('$name');
}
''';

void main() {
  const rule = SeveralPublicWidgetsInFile();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places,
  ) async {
    final text = "import 'package:flutter/widgets.dart';\n\n$source";
    expect(await violationsOf(rule, text), [
      for (final (place, inside) in places)
        isViolationOf(rule.name, rangeOfText(text, place, inside: inside)),
    ]);
  }

  group('several_public_widgets_in_file declares', () {
    test('that it is an advisory Flutter rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'several_public_widgets_in_file');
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

  group('several_public_widgets_in_file reports', () {
    test('a second public widget, at its name, with the message and the '
        'how-to-fix text of the rule', () async {
      final source =
          "import 'package:flutter/widgets.dart';\n\n"
          '${statelessNamed('ProfilePage')}\n${statelessNamed('ProfileHeader')}';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'ProfileHeader', inside: 'class ProfileHeader'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('every public widget after the first: stateless, stateful and '
        'inherited, not the first', () async {
      await expectReported(
        '''
${statelessNamed('Page')}

class Panel extends StatefulWidget {
  const Panel({super.key});

  @override
  State<Panel> createState() => PanelState();
}

class PanelState extends State<Panel> {
  @override
  Widget build(BuildContext context) => const Text('panel');
}

class Scope extends InheritedWidget {
  const Scope({super.key, required super.child});

  @override
  bool updateShouldNotify(Scope oldWidget) => false;
}
''',
        [('Panel', 'class Panel'), ('Scope', 'class Scope')],
      );
    });
  });

  group('several_public_widgets_in_file is silent for', () {
    test('one public widget with private helper widgets, its state, an '
        'abstract base widget and classes that are no widgets', () async {
      await expectReported('''
abstract class Section extends StatelessWidget {
  const Section({super.key});
}

${statelessNamed('Page')}

${statelessNamed('_Header')}

class _Footer extends StatefulWidget {
  const _Footer();

  @override
  State<_Footer> createState() => _FooterState();
}

class _FooterState extends State<_Footer> {
  @override
  Widget build(BuildContext context) => const Text('footer');
}

class PageModel {
  const PageModel(this.title);
  final String title;
}

enum PageKind { home, settings }
''', []);
    });
  });
}
