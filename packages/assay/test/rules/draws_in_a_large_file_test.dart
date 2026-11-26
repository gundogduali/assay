/// What follows a generator of random numbers kept in a field to where it
/// is made, on a file of many declarations with many values drawn from
/// it: `weak_random_for_secret` and the reading of the value a field is
/// given. Each takes a time that grows with the file, and not with the
/// file times the values drawn.
///
/// A time is never held to a limit of its own here, since the machine that
/// runs the tests can be busy: the time for the large file is held against
/// the time for as many small ones, taken in the same moment.
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// How many declarations and values drawn the small file holds.
const _declarations = 500;
const _draws = 25;

/// How many times as many the large file holds.
const _times = 16;

/// How many times as long the large file may take as [_times] small ones.
/// The same work takes about as long, and a file that is read once for
/// each value drawn takes [_times] times as long.
const _generous = 4;

/// A file of [declarations] constants and a class whose field keeps a
/// generator, of which [draws] functions named for a token draw a value.
String _sourceWith({required int declarations, required int draws}) => [
  "import 'dart:math';",
  '',
  for (var index = 0; index < declarations; index++)
    'const size$index = $index;',
  '',
  'class Tokens {',
  '  final _random = Random();',
  '',
  for (var index = 0; index < draws; index++)
    "  String token$index() => '\${_random.nextInt(1 << 30)}';",
  '}',
  '',
].join('\n');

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

void main() {
  late Directory directory;
  late AnalysisContextCollection collection;
  late ResolvedUnit small;
  late ResolvedUnit large;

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
          .createTempSync('assay_draws_')
          .resolveSymbolicLinksSync(),
    );
    collection = AnalysisContextCollection(includedPaths: [directory.path]);
    small = await resolved(
      'small.dart',
      _sourceWith(declarations: _declarations, draws: _draws),
    );
    large = await resolved(
      'large.dart',
      _sourceWith(declarations: _declarations * _times, draws: _draws * _times),
    );
  });

  tearDownAll(() async {
    await collection.dispose();
    directory.deleteSync(recursive: true);
  });

  test('weak_random_for_secret judges a file of many values drawn from a '
      'generator of a field in a time that grows with the file', () {
    const rule = WeakRandomForSecret();
    final parameters = RuleParameters(rule.parameterSchema);

    expect(rule.violationsIn(large, parameters), hasLength(_draws * _times));
    final ofSmall = _shortestOf(() {
      for (var time = 0; time < _times; time++) {
        rule.violationsIn(small, parameters);
      }
    });
    final ofLarge = _shortestOf(() => rule.violationsIn(large, parameters));

    expect(
      ofLarge,
      lessThan(ofSmall * _generous),
      reason:
          'A file of ${_draws * _times} values drawn took $ofLarge, and '
          '$_times files of $_draws took $ofSmall.',
    );
  });
}
