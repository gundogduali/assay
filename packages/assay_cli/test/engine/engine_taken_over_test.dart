import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/memory_project.dart';

/// One defect at one place is one violation in assay's engine: where a rule
/// that takes over the violations of another judges a file, the place it
/// takes over carries its violation alone; where it does not judge the
/// file, the other rule reports there as it always does. The test of the
/// plugin adapter in the `assay` package states the same for the analyzer
/// host.
void main() {
  final rules = RuleRegistry(const [
    AvoidNonNullAssertion(),
    IncompleteEnumMapLookup(),
    AvoidLate(),
    LateFieldNeverAssigned(),
  ]);

  /// What the engine reports in [files] under a preset that switches on
  /// the rules named [rulesOn], with [assayKey] in the root options file.
  Future<AssayResult> judge(
    Map<String, String> files, {
    Iterable<String> rulesOn = const [
      'avoid_non_null_assertion',
      'incomplete_enum_map_lookup',
      'avoid_late',
      'late_field_never_assigned',
    ],
    String assayKey = '',
  }) async {
    final project = memoryProject({
      'analysis_options.yaml': '$adoptsPreset$assayKey',
      ...files,
    }, rulesOn: rulesOn);
    try {
      final configuration = project.readConfiguration(rules);
      expect(configuration.errors, isEmpty);
      return await Engine(rules: rules).judge(project, configuration);
    } finally {
      await project.dispose();
    }
  }

  String place(ResultViolation violation) =>
      '${violation.rule} ${violation.file}:${violation.range.startLine}:'
      '${violation.range.startColumn}';

  group(
    'in the engine, incomplete_enum_map_lookup, where it judges a file,',
    () {
      test('takes over the violation of avoid_non_null_assertion at the ! '
          'after a lookup it reports, and leaves a ! in the key and a ! of a '
          'lookup it does not report to that rule', () async {
        final result = await judge({'lib/a.dart': _lookups});

        expect(result.violations.map(place), [
          'incomplete_enum_map_lookup lib/a.dart:11:32',
          'incomplete_enum_map_lookup lib/a.dart:13:35',
          'avoid_non_null_assertion lib/a.dart:13:49',
          'avoid_non_null_assertion lib/a.dart:16:50',
        ]);
        expect(result.hiddenViolations, isEmpty);
      });

      test('leaves the ! taken over unreported where a suppression hides its '
          'own violation', () async {
        final result = await judge({
          'lib/a.dart': _lookups.replaceFirst(
            'String label(',
            '// The map is filled before the first lookup.\n'
                '// ignore: incomplete_enum_map_lookup\n'
                'String label(',
          ),
        });

        expect(result.violations.map(place), [
          'incomplete_enum_map_lookup lib/a.dart:15:35',
          'avoid_non_null_assertion lib/a.dart:15:49',
          'avoid_non_null_assertion lib/a.dart:18:50',
        ]);
        expect(result.hiddenViolations.map(place), [
          'incomplete_enum_map_lookup lib/a.dart:13:32',
        ]);
      });
    },
  );

  group('in the engine, avoid_non_null_assertion reports every ! of the '
      'lookups', () {
    const everyBang = [
      'avoid_non_null_assertion lib/a.dart:11:47',
      'avoid_non_null_assertion lib/a.dart:13:49',
      'avoid_non_null_assertion lib/a.dart:13:58',
      'avoid_non_null_assertion lib/a.dart:16:50',
    ];

    test('where the rule map does not switch incomplete_enum_map_lookup '
        'on', () async {
      final result = await judge(
        {'lib/a.dart': _lookups},
        rulesOn: ['avoid_non_null_assertion'],
      );

      expect(result.violations.map(place), everyBang);
    });

    test('where incomplete_enum_map_lookup is switched off', () async {
      final result = await judge(
        {'lib/a.dart': _lookups},
        assayKey: '''
assay:
  rules:
    incomplete_enum_map_lookup: {enabled: false}
''',
      );

      expect(result.violations.map(place), everyBang);
    });

    test('in a file that the own exclude of incomplete_enum_map_lookup '
        'covers, and not at the ! it takes over beside it', () async {
      final result = await judge(
        {'lib/legacy/a.dart': _lookups, 'lib/b.dart': _lookups},
        assayKey: '''
assay:
  rules:
    incomplete_enum_map_lookup: {exclude: ["lib/legacy/**"]}
''',
      );

      expect(
        result.violations
            .where((violation) => violation.file == 'lib/legacy/a.dart')
            .map(place),
        [
          for (final violation in everyBang)
            violation.replaceFirst('lib/a.dart', 'lib/legacy/a.dart'),
        ],
      );
      expect(
        result.violations
            .where((violation) => violation.file == 'lib/b.dart')
            .map((violation) => violation.rule),
        [
          'incomplete_enum_map_lookup',
          'incomplete_enum_map_lookup',
          'avoid_non_null_assertion',
          'avoid_non_null_assertion',
        ],
      );
    });
  });

  group('in the engine, late_field_never_assigned', () {
    test('takes over the violation of avoid_late at a private field that '
        'nothing assigns and something reads, where it judges the file, and '
        'leaves the other late fields to that rule', () async {
      final result = await judge({'lib/a.dart': _session});

      expect(result.violations.map(place), [
        'late_field_never_assigned lib/a.dart:2:15',
        'avoid_late lib/a.dart:3:15',
        'avoid_late lib/a.dart:4:15',
      ]);
    });

    test('leaves that field to avoid_late, with the message that nothing '
        'assigns it, where it is switched off', () async {
      final result = await judge(
        {'lib/a.dart': _session},
        assayKey: '''
assay:
  rules:
    late_field_never_assigned: {enabled: false}
''',
      );

      expect(result.violations.map(place), [
        'avoid_late lib/a.dart:2:15',
        'avoid_late lib/a.dart:3:15',
        'avoid_late lib/a.dart:4:15',
      ]);
      expect(result.violations.map((violation) => violation.message), [
        AvoidLate.unassignedMessage,
        AvoidLate.unassignedMessage,
        const AvoidLate().message,
      ]);
    });
  });
}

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
