/// What reads the comments of a file, on a line that holds thousands of
/// them: the suppression scanner and the two rules that go by where a
/// comment stands on its line. Each takes a time that grows with the line,
/// and not with its square.
///
/// A time is never held to a limit of its own here, since the machine that
/// runs the tests can be busy: the time for one line of many comments is
/// held against the time for as many comments on lines of a few each,
/// taken in the same moment.
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// How many comments the short line holds.
const _few = 2500;

/// How many times as many the long line holds.
const _times = 32;

/// How many times as long the long line may take as [_times] short ones.
/// The same work takes about as long, and a line that is read once for
/// each of its comments takes [_times] times as long.
const _generous = 8;

/// A file whose one line holds [count] block comments behind a statement.
String _sourceWith(int count) =>
    'int a = 1; ${List.filled(count, '/* x */').join(' ')}\n';

/// The shortest of three times that [work] took.
Duration _shortestOf(void Function() work) {
  var shortest = const Duration(days: 1);
  for (var run = 0; run < 3; run++) {
    final watch = Stopwatch()..start();
    work();
    watch.stop();
    if (watch.elapsed < shortest) shortest = watch.elapsed;
  }
  return shortest;
}

/// Expects that [judge] takes no more than [_generous] times as long for
/// [many], the long line, as for [few], the short line, [_times] times
/// over.
void _expectATimeThatGrowsWithTheLine<T>(
  void Function(T file) judge, {
  required T few,
  required T many,
}) {
  // Once before the clock runs, so that nothing is compiled under it.
  judge(few);
  final ofFew = _shortestOf(() {
    for (var time = 0; time < _times; time++) {
      judge(few);
    }
  });
  final ofMany = _shortestOf(() => judge(many));

  expect(
    ofMany,
    lessThan(ofFew * _generous),
    reason:
        'One line of ${_few * _times} comments took $ofMany, and $_times '
        'lines of $_few comments took $ofFew.',
  );
}

void main() {
  late Directory directory;
  late AnalysisContextCollection collection;
  late ResolvedUnit few;
  late ResolvedUnit many;

  Future<ResolvedUnit> resolved(String name, String source) async {
    final path = p.join(directory.path, 'lib', name);
    File(path)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(source);
    final result = await collection
        .contextFor(path)
        .currentSession
        .getResolvedUnit(path);
    return ResolvedUnit.of(result as ResolvedUnitResult);
  }

  setUpAll(() async {
    directory = Directory(
      Directory.systemTemp
          .createTempSync('assay_lines_')
          .resolveSymbolicLinksSync(),
    );
    Directory(p.join(directory.path, 'lib')).createSync();
    collection = AnalysisContextCollection(includedPaths: [directory.path]);
    few = await resolved('few.dart', _sourceWith(_few));
    many = await resolved('many.dart', _sourceWith(_few * _times));
  });

  tearDownAll(() async {
    await collection.dispose();
    directory.deleteSync(recursive: true);
  });

  group('a line of thousands of comments is read in a time that grows '
      'with the line', () {
    test('by the suppression scanner', () {
      expect(scanSuppressions(many.content), isEmpty);
      _expectATimeThatGrowsWithTheLine(
        scanSuppressions,
        few: few.content,
        many: many.content,
      );
    });

    for (final rule in const <Rule>[
      SuppressionRequiresJustification(),
      NoCommentedOutCode(),
    ]) {
      test('by ${rule.name}', () {
        final parameters = RuleParameters(rule.parameterSchema);

        expect(rule.violationsIn(many, parameters), isEmpty);
        _expectATimeThatGrowsWithTheLine(
          (unit) => rule.violationsIn(unit, parameters),
          few: few,
          many: many,
        );
      });
    }
  });
}
