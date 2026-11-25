import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `incomplete_enum_map_lookup`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = IncompleteEnumMapLookup();

  const source = '''
enum Status { draft, active, archived }

const _labels = {Status.draft: 'Draft', Status.active: 'Active'};

String label(Status status) => _labels[status]!;
''';

  group('incomplete_enum_map_lookup in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, '_labels[status]'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
enum Status { draft, active, archived }

const _labels = {Status.draft: 'Draft', Status.active: 'Active'};

String label(Status status) => _labels[status] ?? '-';
''', []),
      );
    });
  });
}
