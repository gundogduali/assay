/// The cross-file check `duplicated_code` on small projects on disk, judged
/// with the real analyzer: which regions of the shipped code copies of a
/// block of code cover, and the other places each names.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/copied_code.dart';
import '../support/throwaway_repository.dart';

/// The two copies of the function of [summaryLibrary] in two screens.
final Map<String, String> _twoScreens = {
  'lib/screens/home.dart': summaryLibrary('homeSummary'),
  'lib/screens/detail.dart': summaryLibrary('detailSummary'),
};

/// What the copy in each screen of [_twoScreens] reports.
const _ofTheTwoScreens = [
  'lib/screens/detail.dart:4:21-32:2 This block of 29 lines is duplicated '
      'at lib/screens/home.dart:4-32. [lib/screens/home.dart:4:19-32:2]',
  'lib/screens/home.dart:4:19-32:2 This block of 29 lines is duplicated at '
      'lib/screens/detail.dart:4-32. [lib/screens/detail.dart:4:21-32:2]',
];

/// Runs the cross-file checks named [only], or every check, on the project
/// at [root], beside no SDK.
Future<AssayResult> _run(String root, {Set<String> only = const {}}) {
  final project = Project(root);
  addTearDown(project.dispose);
  return CrossFileChecks(
    Engine(rules: ruleRegistry, sdk: null),
  ).run(project, project.readConfiguration(ruleRegistry), only: only);
}

/// The results of `duplicated_code` in [result], each as its place, its
/// message and its related places.
List<String> _duplicatedIn(AssayResult result) => [
  for (final violation in result.violations)
    if (violation.rule == 'duplicated_code')
      '${violation.file}:${violation.range} ${violation.message} '
          '${violation.relatedPlaces}',
];

void main() {
  group('duplicated_code, on a function copied into two screens,', () {
    late AssayResult result;

    setUpAll(() async {
      result = await _run(await projectWithCopies(_twoScreens));
    });

    test('reports one result in each file, which names the other copy as '
        'its place and its related place', () {
      expect(_duplicatedIn(result), _ofTheTwoScreens);
    });

    test('reports an advisory result of the cross-file checks that says how '
        'to fix it', () {
      final violation = result.violations.firstWhere(
        (violation) => violation.rule == 'duplicated_code',
      );

      expect(violation.source, ViolationSource.crossFile);
      expect(violation.tier, Tier.advisory);
      expect(
        violation.howToFix,
        'Move the shared code into one function, widget or class, and use '
        'it from each place.',
      );
    });

    test('says that it ran, and holds the duplication it found', () {
      final report = result.crossFile;

      expect(report?.namesWith(CrossFileCheckStatus.ran), [
        'unused_code',
        'unused_files',
        'unused_l10n',
        'unnecessary_nullable',
        'duplicated_code',
      ]);
      expect(report?.duplication?.total.duplicatedLines, 58);
    });
  });

  group('duplicated_code', () {
    test('runs alone when it is the check asked for', () async {
      final result = await _run(
        await projectWithCopies(_twoScreens),
        only: {'duplicated_code'},
      );

      expect(_duplicatedIn(result), _ofTheTwoScreens);
      expect(result.crossFile?.namesWith(CrossFileCheckStatus.ran), [
        'duplicated_code',
      ]);
    });

    test('finds no copy in a test, in a file of an excluded path, in a file '
        'with the header of generated code, in a path its own exclude '
        'covers, or in a file that does not compile', () async {
      final result = await _run(
        await projectWithCopies(
          {
            'lib/screens/home.dart': summaryLibrary('homeSummary'),
            'test/home_test.dart': summaryLibrary('testedSummary'),
            'lib/screens/home.g.dart': summaryLibrary('builtSummary'),
            'lib/screens/generated.dart':
                '// GENERATED CODE - DO NOT MODIFY BY HAND\n'
                '${summaryLibrary('generatedSummary')}',
            'lib/legacy/home.dart': summaryLibrary('legacySummary'),
            'lib/screens/broken.dart':
                '${summaryLibrary('brokenSummary')}'
                'int broken() {\n  return 1\n}\n',
          },
          options:
              'assay:\n'
              '  cross_file:\n'
              '    duplicated_code:\n'
              '      exclude: ["lib/legacy/**"]\n',
        ),
        only: {'duplicated_code'},
      );

      expect(_duplicatedIn(result), isEmpty);
      expect(result.crossFile?.duplication?.files.keys, [
        for (final file in ['lib/screens/home.dart', orderModelFile])
          endsWith(file),
      ]);
    });

    test('is not silenced by a suppression comment', () async {
      final result = await _run(
        await projectWithCopies({
          'lib/screens/home.dart': summaryLibrary(
            'homeSummary',
          ).replaceFirst('String', '// ignore: duplicated_code\nString'),
          'lib/screens/detail.dart': summaryLibrary(
            'detailSummary',
          ).replaceFirst('String', '// ignore: assay/duplicated_code\nString'),
        }),
        only: {'duplicated_code'},
      );

      expect(_duplicatedIn(result), hasLength(2));
    });

    test('runs nothing and reads no tokens where it is switched off', () async {
      final root = await projectWithCopies(
        _twoScreens,
        options: 'assay:\n  cross_file:\n    duplicated_code: false\n',
      );
      final project = Project(root);
      addTearDown(project.dispose);
      final configuration = project.readConfiguration(ruleRegistry);

      final result = await _run(root);
      final facts = await const CrossFilePass().read(project, configuration);

      expect(_duplicatedIn(result), isEmpty);
      expect(result.crossFile?.namesWith(CrossFileCheckStatus.off), [
        'duplicated_code',
      ]);
      expect(result.crossFile?.duplication, isNull);
      expect([for (final file in facts.files) ?file.tokens], isEmpty);
    });

    test('reads the tokens only of the files it reads, where the pass is '
        'asked for it', () async {
      final root = await projectWithCopies({
        ..._twoScreens,
        'test/home_test.dart': summaryLibrary('testedSummary'),
      });
      final project = Project(root);
      addTearDown(project.dispose);
      final configuration = project.readConfiguration(ruleRegistry);

      final facts = await const CrossFilePass().read(
        project,
        configuration,
        forChecks: {CrossFileCheck.duplicatedCode},
      );

      expect(
        [
          for (final file in facts.files)
            if (file.tokens != null) file.file,
        ],
        ['lib/screens/detail.dart', 'lib/screens/home.dart', orderModelFile],
      );
    });

    test('names three other places and how many more, and relates the '
        'first ten in the order of their paths', () async {
      final copies = [
        for (var i = 1; i <= 12; i++) 'lib/copies/c${'$i'.padLeft(2, '0')}',
      ];
      final result = await _run(
        await projectWithCopies({
          for (final copy in copies) '$copy.dart': summaryLibrary('summary'),
        }),
        only: {'duplicated_code'},
      );

      final first = result.violations.first;
      expect(first.file, 'lib/copies/c01.dart');
      expect(
        first.message,
        'This block of 29 lines is duplicated at lib/copies/c02.dart:4-32, '
        'lib/copies/c03.dart:4-32, lib/copies/c04.dart:4-32 and 8 more '
        'places.',
      );
      expect(first.relatedPlaces.map((place) => place.file), [
        for (final copy in copies.skip(1).take(10)) '$copy.dart',
      ]);
    });

    test('keeps the place of each result of a pair where a third copy of '
        'the middle of the pair is added', () async {
      final root = await projectWithCopies(_twoScreens);
      final before = await _run(root, only: {'duplicated_code'});
      writeFile(root, 'lib/screens/tally.dart', tallyLibrary);

      final after = await _run(root, only: {'duplicated_code'});

      expect(_fingerprintsOf(after), containsAll(_fingerprintsOf(before)));
      expect(_duplicatedIn(after), [
        'lib/screens/detail.dart:4:21-32:2 This block of 29 lines is '
            'duplicated at lib/screens/home.dart:4-32 and '
            'lib/screens/tally.dart:5-23. [lib/screens/home.dart:4:19-32:2, '
            'lib/screens/tally.dart:5:3-23:4]',
        'lib/screens/home.dart:4:19-32:2 This block of 29 lines is '
            'duplicated at lib/screens/detail.dart:4-32 and '
            'lib/screens/tally.dart:5-23. [lib/screens/detail.dart:4:21-32:2, '
            'lib/screens/tally.dart:5:3-23:4]',
        'lib/screens/tally.dart:5:3-23:4 This block of 19 lines is '
            'duplicated at lib/screens/detail.dart:8-26 and '
            'lib/screens/home.dart:8-26. [lib/screens/detail.dart:8:3-26:4, '
            'lib/screens/home.dart:8:3-26:4]',
      ]);
    });
  });
}

/// The fingerprints of the results of [result].
List<Fingerprint> _fingerprintsOf(AssayResult result) => [
  for (final violation in result.violations) violation.fingerprint,
];
