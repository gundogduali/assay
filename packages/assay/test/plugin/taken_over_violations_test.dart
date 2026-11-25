import 'package:assay/assay.dart';
import 'package:assay/src/plugin/configured_rule_parameters.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The plugin adapter of a rule whose violations another rule takes over,
/// bound to the `assay:` key, in the analyzer host: whether the place
/// carries the violation of the rule under test depends on whether the rule
/// that takes it over judges the file, by the rule map, `enabled` and its
/// own `exclude`. The project of each test adopts a `core` preset of its
/// own, the one its `assay_lints` package ships.
void main() {
  /// Runs [body] against [rule], which [taker] takes over, in a project
  /// whose preset switches on the rules named [rulesOn] and whose root
  /// options file says [assayKey] besides.
  Future<void> inProject(
    ({Rule rule, Rule taker}) pair,
    Iterable<String> rulesOn,
    String assayKey,
    Future<void> Function(AnalyzerHost host) body,
  ) => inAnalyzerHostTakenOverBy(
    [pair.taker],
    pair.rule,
    parameters: ConfiguredRuleParameters(ruleRegistry),
    (host) async {
      host
        ..shipPreset('core', _presetOf(rulesOn))
        ..writeOptions('include: package:assay_lints/core.yaml\n$assayKey');
      await body(host);
    },
  );

  group('avoid_non_null_assertion, which incomplete_enum_map_lookup takes '
      'over, in the analyzer host,', () {
    const pair = (
      rule: AvoidNonNullAssertion(),
      taker: IncompleteEnumMapLookup(),
    );
    const both = ['avoid_non_null_assertion', 'incomplete_enum_map_lookup'];

    /// The offsets of the violations of the rule in [source] at [path].
    Future<List<int>> offsetsIn(AnalyzerHost host, String path) async => [
      for (final diagnostic in await host.violationsAt(path, _lookups))
        diagnostic.offset,
    ];

    test('is silent at the ! of a lookup that the other rule reports, and '
        'still reports a ! in its key and a ! of a lookup that the other '
        'rule does not report', () async {
      await inProject(pair, both, '', (host) async {
        expect(await offsetsIn(host, 'lib/a.dart'), [
          _lookupsInnerBang,
          _lookupsGuardedBang,
        ]);
      });
    });

    test('reports every ! where the rule map does not switch the other rule '
        'on', () async {
      await inProject(pair, ['avoid_non_null_assertion'], '', (host) async {
        expect(await offsetsIn(host, 'lib/a.dart'), _lookupsEveryBang);
      });
    });

    test('reports every ! where the other rule is switched off', () async {
      await inProject(
        pair,
        both,
        '''
assay:
  rules:
    incomplete_enum_map_lookup: {enabled: false}
''',
        (host) async {
          expect(await offsetsIn(host, 'lib/a.dart'), _lookupsEveryBang);
        },
      );
    });

    test("reports every ! in a file that the other rule's own exclude "
        'covers, and is silent at the one it takes over beside it', () async {
      await inProject(
        pair,
        both,
        '''
assay:
  rules:
    incomplete_enum_map_lookup: {exclude: ["lib/legacy/**"]}
''',
        (host) async {
          expect(await offsetsIn(host, 'lib/legacy/a.dart'), _lookupsEveryBang);
          expect(await offsetsIn(host, 'lib/b.dart'), [
            _lookupsInnerBang,
            _lookupsGuardedBang,
          ]);
        },
      );
    });

    test('reports every ! where the configuration is in error, as the '
        'analyzer may then not run the other rule', () async {
      await inProject(
        pair,
        both,
        '''
assay:
  rules:
    incomplete_enum_map_lookup: {enabled: sometimes}
''',
        (host) async {
          expect(await offsetsIn(host, 'lib/a.dart'), _lookupsEveryBang);
        },
      );
    });
  });

  group('avoid_late, which late_field_never_assigned takes over, in the '
      'analyzer host,', () {
    const pair = (rule: AvoidLate(), taker: LateFieldNeverAssigned());
    const both = ['avoid_late', 'late_field_never_assigned'];

    /// The name of the variable at each violation of the rule in the file
    /// [_session] at `lib/a.dart`, with whether its message says that
    /// nothing assigns it.
    Future<List<(String, bool)>> reportedIn(AnalyzerHost host) async => [
      for (final diagnostic in await host.violationsAt('lib/a.dart', _session))
        (
          _session.substring(
            diagnostic.offset,
            diagnostic.offset + diagnostic.length,
          ),
          diagnostic.message == AvoidLate.unassignedMessage,
        ),
    ];

    test('is silent at a private field that nothing assigns and something '
        'reads, which the other rule reports, and still reports the '
        'others', () async {
      await inProject(pair, both, '', (host) async {
        expect(await reportedIn(host), [('_unread', true), ('name', false)]);
      });
    });

    test('reports that field as well, with the message that nothing assigns '
        'it, where the other rule is switched off', () async {
      await inProject(
        pair,
        both,
        '''
assay:
  rules:
    late_field_never_assigned: {enabled: false}
''',
        (host) async {
          expect(await reportedIn(host), [
            ('_read', true),
            ('_unread', true),
            ('name', false),
          ]);
        },
      );
    });
  });
}

/// The text of a preset file that switches on the rules named [rules].
String _presetOf(Iterable<String> rules) => [
  'plugins:',
  '  assay:',
  '    version: 0.1.0-dev',
  '    diagnostics:',
  for (final rule in rules) '      $rule: true',
  '',
].join('\n');

/// Lookups in a map keyed by an enum that leaves a constant out: two that
/// `incomplete_enum_map_lookup` reports, one of them with a `!` in its key,
/// and one under a condition that it does not report.
const _lookups = '''
enum Status { draft, active, archived }

const _labels = {Status.draft: 'Draft', Status.active: 'Active'};

class Holder {
  const Holder(this.status);

  final Status status;
}

String label(Status status) => _labels[status]!;

String labelOf(Holder? holder) => _labels[holder!.status]!;

String? known(Status status) =>
    _labels.containsKey(status) ? _labels[status]! : null;
''';

/// The offset in [_lookups] of the `!` after the lookup of `label`.
final int _lookupsBang =
    _lookups.indexOf('_labels[status]!;') + '_labels[status]'.length;

/// The offset in [_lookups] of the `!` in the key of the lookup of
/// `labelOf`.
final int _lookupsInnerBang = _lookups.indexOf('holder!.') + 'holder'.length;

/// The offset in [_lookups] of the `!` after the lookup of `labelOf`.
final int _lookupsOuterBang = _lookups.indexOf('.status]!') + '.status]'.length;

/// The offset in [_lookups] of the `!` after the lookup under a condition.
final int _lookupsGuardedBang =
    _lookups.indexOf('_labels[status]! :') + '_labels[status]'.length;

/// The offsets of every `!` in [_lookups], in source order.
final List<int> _lookupsEveryBang = [
  _lookupsBang,
  _lookupsInnerBang,
  _lookupsOuterBang,
  _lookupsGuardedBang,
];

/// Late fields with no initializer: one that nothing assigns and something
/// reads, one that nothing assigns or reads, and a public one.
const _session = r'''
class Session {
  late String _read;
  late String _unread;
  late String name;

  String describe() => '$_read $name';
}
''';
