import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = CollectionIdentityComparison();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'collection_identity_comparison',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('collection_identity_comparison declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with no fix', () {
      expect(rule.name, 'collection_identity_comparison');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
    });

    test('the rule parameter identity_methods, whose default names operator '
        '== and the methods that compare an old and a new value', () {
      expect(rule.parameterSchema.own, [
        CollectionIdentityComparison.identityMethods,
      ]);
      expect(
        CollectionIdentityComparison.identityMethods.name,
        'identity_methods',
      );
      expect(CollectionIdentityComparison.identityMethods.defaultValue, [
        '==',
        'didUpdateWidget',
        'shouldRepaint',
        'shouldRebuild',
        'shouldReclip',
        'shouldRelayout',
        'updateShouldNotify',
        'buildWhen',
        'listenWhen',
      ]);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('collection_identity_comparison reports', () {
    test('two lists compared with ==, with the message and the how-to-fix '
        'text of the rule', () async {
      final violations = await violationsOf(rule, '''
bool same(List<int> a, List<int> b) => a == b;
''');

      expect(violations, [reportedAt(1, 40, 'a == b')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('sets, maps, iterables and nullable lists, with == and !=, and a '
        'list literal that is created anew', () async {
      final violations = await violationsOf(rule, '''
void run(
  Set<int> s,
  Set<int> t,
  Map<String, int> m,
  Map<String, int> n,
  Iterable<int> i,
  List<int>? l,
  List<int> k,
) {
  print(s == t);
  print(m != n);
  print(i == k);
  print(l == k);
  print(k == [1, 2]);
}
''');

      expect(violations, [
        reportedAt(10, 9, 's == t'),
        reportedAt(11, 9, 'm != n'),
        reportedAt(12, 9, 'i == k'),
        reportedAt(13, 9, 'l == k'),
        reportedAt(14, 9, 'k == [1, 2]'),
      ]);
    });

    test(
      'in a method of another name than those of identity_methods',
      () async {
        final violations = await violationsOf(rule, '''
class Holder {
  Holder(this.items);
  final List<int> items;

  bool changed(Holder old) => old.items != items;
}
''');

        expect(violations, [reportedAt(5, 31, 'old.items != items')]);
      },
    );
  });

  group('collection_identity_comparison does not report', () {
    test('inside operator == and the methods that compare an old and a new '
        'value, where identity is meant', () async {
      final violations = await violationsOf(rule, '''
class Holder {
  Holder(this.items);
  final List<int> items;

  @override
  bool operator ==(Object other) =>
      other is Holder && other.items == items;

  @override
  int get hashCode => items.hashCode;

  void didUpdateWidget(Holder old) {
    if (old.items != items) print('changed');
  }

  bool shouldRepaint(Holder old) => old.items != items;

  bool updateShouldNotify(Holder old) => old.items != items;
}
''');

      expect(violations, isEmpty);
    });

    test('in a function passed as buildWhen or listenWhen', () async {
      final violations = await violationsOf(rule, '''
void watch({required bool Function(List<int>, List<int>) buildWhen}) {}

void run() {
  watch(buildWhen: (previous, current) => previous != current);
}
''');

      expect(violations, isEmpty);
    });

    test('a comparison with a constant, with null, or of one collection '
        'with a value of another type', () async {
      final violations = await violationsOf(rule, '''
const none = <int>[];

void run(List<int>? items, Object other) {
  print(items == const []);
  print(items == none);
  print(items == null);
  print(items == other);
}
''');

      expect(violations, isEmpty);
    });

    test('a collection whose type declares an == of its own outside the '
        'SDK', () async {
      final violations = await violationsOf(rule, '''
import 'dart:collection';

class Values extends ListBase<int> {
  final List<int> _inner = [];

  @override
  int get length => _inner.length;

  @override
  set length(int value) => _inner.length = value;

  @override
  int operator [](int index) => _inner[index];

  @override
  void operator []=(int index, int value) => _inner[index] = value;

  @override
  bool operator ==(Object other) => other is Values && other.length == length;

  @override
  int get hashCode => length;
}

bool same(Values a, Values b) => a == b;
''');

      expect(violations, isEmpty);
    });

    test('a method that identity_methods names, and reports again in '
        'operator == where the project replaces the list', () async {
      final violations = await violationsOf(
        rule,
        '''
class Holder {
  Holder(this.items);
  final List<int> items;

  bool sameAs(Holder old) => old.items == items;

  @override
  bool operator ==(Object other) => other is Holder && other.items == items;

  @override
  int get hashCode => 0;
}
''',
        parameters: {
          'identity_methods': ['sameAs'],
        },
      );

      expect(violations, [reportedAt(8, 56, 'other.items == items')]);
    });
  });

  group("collection_identity_comparison, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
bool run(List<int> a, List<int> b) {
  // The cache hands out the same list until it is refreshed.
  // ignore: collection_identity_comparison
  final same = a == b;
  return same || a != b;
}
''');

      expect(violations, [reportedAt(5, 18, 'a != b')]);
    });
  });
}
