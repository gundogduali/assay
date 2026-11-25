import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = IncompleteEnumMapLookup();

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

  const status = '''
enum Status { draft, active, archived, deleted, hidden }

const _labels = {Status.draft: 'Draft', Status.active: 'Active'};
''';

  group('incomplete_enum_map_lookup declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'incomplete_enum_map_lookup');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('that it takes over the violations of avoid_non_null_assertion, '
        'which reports the ! after the lookup', () {
      expect(rule.takesOver, {'avoid_non_null_assertion'});
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('incomplete_enum_map_lookup reports', () {
    test('a lookup with a parameter of the enum asserted with a !, at the '
        'lookup, with a message that names the map and the first three '
        'missing constants', () async {
      const source =
          '''
$status
String label(Status status) => _labels[status]!;
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, '_labels[status]')),
      ]);
      expect(
        violations.single.message,
        "'_labels' has no entry for 'Status.archived', 'Status.deleted', "
        "'Status.hidden', so this lookup throws for them.",
      );
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a missing constant, a cast to a type that is not nullable, a '
        'field of the enum, a loop over the values and a function literal '
        'given to a method of the values; a final local map and a private '
        'final field that are only read', () async {
      await expectReported(
        '''
$status
class Badge {
  Badge(this.status);

  final Status status;

  final _icons = {Status.draft: 1, Status.deleted: 2};

  int get icon => _icons[status]!;

  String get text => _labels[Status.hidden] as String;

  List<String> all() {
    final short = {Status.draft: 'd'};
    final found = [for (final each in Status.values) short[each]!];
    return [...found, ...Status.values.map((each) => _labels[each]!)];
  }
}
''',
        [
          ('_icons[status]', '_icons[status]'),
          ('_labels[Status.hidden]', '_labels[Status.hidden]'),
          ('short[each]', 'short[each]'),
          ('_labels[each]', '_labels[each]'),
        ],
      );
    });

    test(
      'a message that counts the missing constants after the third',
      () async {
        const source = '''
enum Day { mon, tue, wed, thu, fri, sat, sun }

const _work = {Day.mon: 8, Day.tue: 8};

int hours(Day day) => _work[day]!;
''';
        final violations = await violationsOf(rule, source);

        expect(
          violations.single.message,
          "'_work' has no entry for 'Day.wed', 'Day.thu', 'Day.fri' and 2 more, "
          'so this lookup throws for them.',
        );
      },
    );
  });

  group('incomplete_enum_map_lookup is silent for', () {
    test('a map with every constant, a lookup with a fallback, a present '
        'constant and a lookup that is not asserted', () async {
      await expectReported('''
$status
const _all = {
  Status.draft: 1,
  Status.active: 2,
  Status.archived: 3,
  Status.deleted: 4,
  Status.hidden: 5,
};

String text(Status status) =>
    '\${_all[status]!} \${_labels[status] ?? '-'} \${_labels[Status.draft]!}'
    ' \${_labels[status]}';
''', []);
    });

    test('a lookup under a condition that names the key or the map, in a '
        'case of a switch on the key, and after an if that names it', () async {
      await expectReported('''
$status
String a(Status status) =>
    _labels.containsKey(status) ? _labels[status]! : '-';

String b(Status status) {
  if (status == Status.archived) return '-';
  return _labels[status]!;
}

String c(Status status) => switch (status) {
  Status.draft || Status.active => _labels[status]!,
  _ => '-',
};

String d(Status status) =>
    status.index < 2 && _labels[status]!.isNotEmpty ? 'yes' : 'no';
''', []);
    });

    test('a key that is a local holding what something gave, a parameter of '
        'a function literal over something else, and a loop over a filtered '
        'list', () async {
      await expectReported('''
$status
List<String> shown(List<Status> chosen, String name) {
  final status = Status.values.byName(name);
  return [
    _labels[status]!,
    ...chosen.map((each) => _labels[each]!),
    for (final each in Status.values.take(2)) _labels[each]!,
  ];
}
''', []);
    });

    test('a map that is changed, a map that may be changed elsewhere, a map '
        'with a key that is no constant of the enum, and a map of constants '
        'of two enums', () async {
      await expectReported('''
$status
enum Other { x, y }

final _filled = {Status.draft: 'Draft'};
final publicMap = {Status.draft: 'Draft'};

String fill(Status status, Status chosen) {
  _filled[Status.active] = 'Active';
  final local = {Status.draft: 1, chosen: 2};
  final mixed = <Object, int>{Status.draft: 1, Other.x: 2};
  return '\${_filled[status]!} \${publicMap[status]!} \${local[status]!} '
      '\${mixed[status]!}';
}
''', []);
    });
  });
}
