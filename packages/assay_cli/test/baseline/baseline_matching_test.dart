import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/baselines.dart';

/// A run of assay's engine alone, as `check` is one: it judged [judgedFiles]
/// and found [violations]. Its engine is responsible for `avoid_dynamic` and
/// `max_file_length`, and for no other rule.
BaselineRun _run({
  List<Fingerprint> violations = const [],
  List<String> judgedFiles = const ['lib/a.dart', 'lib/b.dart'],
  List<String> goneFiles = const [],
}) => BaselineRun(
  violations: violations,
  judgedFiles: judgedFiles,
  goneFiles: goneFiles,
  judgesRule: const {'avoid_dynamic', 'max_file_length'}.contains,
);

void main() {
  group('matching the violations of a run with a baseline', () {
    test('tells the known violations from the new ones, and the entries '
        'that match from those that no longer do', () {
      final stillThere = entryOf(file: 'lib/a.dart', digest: 'd1');
      final fixed = entryOf(file: 'lib/a.dart', digest: 'd2');
      final added = fingerprintOf(file: 'lib/b.dart', digest: 'd3');

      final match = matchBaseline(
        Baseline(entries: [stillThere, fixed]),
        _run(violations: [stillThere.fingerprint, added]),
      );

      expect(match.known, {stillThere.fingerprint});
      expect(match.newViolations, {added});
      expect(match.matched, [stillThere]);
      expect(match.noLongerMatching, [fixed]);
      expect(match.notJudged, isEmpty);
    });

    test('takes every violation for new when the baseline is empty', () {
      final violation = fingerprintOf(file: 'lib/a.dart');

      final match = matchBaseline(
        Baseline.empty,
        _run(violations: [violation]),
      );

      expect(match.known, isEmpty);
      expect(match.newViolations, {violation});
      expect(match.noLongerMatching, isEmpty);
    });

    test('tells two violations of one rule on one line apart: the one the '
        'baseline holds is known and the other is new', () {
      final first = entryOf(file: 'lib/a.dart', digest: 'd1');
      final second = fingerprintOf(
        file: 'lib/a.dart',
        digest: 'd1',
        ordinal: 1,
      );

      final match = matchBaseline(
        Baseline(entries: [first]),
        _run(violations: [first.fingerprint, second]),
      );

      expect(match.known, {first.fingerprint});
      expect(match.newViolations, {second});
    });

    test('matches by all four parts: another rule, another file, another '
        'line or another ordinal is another violation', () {
      final entry = entryOf(file: 'lib/a.dart', digest: 'd1');
      final others = [
        fingerprintOf(
          file: 'lib/a.dart',
          digest: 'd1',
          rule: 'max_file_length',
        ),
        fingerprintOf(file: 'lib/b.dart', digest: 'd1'),
        fingerprintOf(file: 'lib/a.dart', digest: 'd2'),
        fingerprintOf(file: 'lib/a.dart', digest: 'd1', ordinal: 1),
      ];

      final match = matchBaseline(
        Baseline(entries: [entry]),
        _run(violations: others),
      );

      expect(match.known, isEmpty);
      expect(match.newViolations, others.toSet());
      expect(match.noLongerMatching, [entry]);
    });

    test('leaves alone an entry whose rule belongs to an engine the run '
        'did not run', () {
      final ofSdkLint = entryOf(file: 'lib/a.dart', rule: 'unused_import');

      final match = matchBaseline(Baseline(entries: [ofSdkLint]), _run());

      expect(match.noLongerMatching, isEmpty);
      expect(match.notJudged, [ofSdkLint]);
    });

    test('leaves alone an entry whose file the run did not judge: one '
        'outside the given paths, or one that does not compile', () {
      final elsewhere = entryOf(file: 'lib/b.dart');

      final match = matchBaseline(
        Baseline(entries: [elsewhere]),
        _run(judgedFiles: ['lib/a.dart']),
      );

      expect(match.noLongerMatching, isEmpty);
      expect(match.notJudged, [elsewhere]);
    });

    test('no longer matches an entry whose file is gone, whichever engine '
        'its rule belongs to', () {
      final ofOwnRule = entryOf(file: 'lib/gone.dart');
      final ofSdkLint = entryOf(file: 'lib/gone.dart', rule: 'unused_import');

      final match = matchBaseline(
        Baseline(entries: [ofOwnRule, ofSdkLint]),
        _run(goneFiles: ['lib/gone.dart']),
      );

      expect(match.noLongerMatching, [ofOwnRule, ofSdkLint]);
      expect(match.notJudged, isEmpty);
    });

    test('holds both tiers alike: it asks for no tier', () {
      final blocking = entryOf(file: 'lib/a.dart');
      final advisory = entryOf(file: 'lib/a.dart', rule: 'max_file_length');

      final match = matchBaseline(
        Baseline(entries: [blocking, advisory]),
        _run(violations: [blocking.fingerprint, advisory.fingerprint]),
      );

      expect(match.known, {blocking.fingerprint, advisory.fingerprint});
    });

    test('changes nothing: the baseline it was given is as it was', () {
      final fixed = entryOf(file: 'lib/a.dart');
      final baseline = Baseline(entries: [fixed]);

      matchBaseline(baseline, _run());

      expect(baseline.entries, [fixed]);
    });
  });

  group('the entries of the cross-file checks', () {
    final orphaned = entryOf(file: 'lib/strings.dart', rule: 'unused_code');
    final stillUnused = entryOf(
      file: 'lib/strings.dart',
      rule: 'unused_code',
      digest: 'd2',
    );
    final inBrokenFile = entryOf(file: 'lib/broken.dart', rule: 'unused_code');
    final ofOtherCheck = entryOf(file: 'lib/old.dart', rule: 'unused_files');
    final baseline = Baseline(
      entries: [orphaned, stillUnused, inBrokenFile, ofOtherCheck],
    );

    test('are spoken for in every file by a run in which their check ran '
        'on the whole project, but in a file the pass could not judge, and '
        'are left alone for a check that did not run', () {
      final match = matchBaseline(
        baseline,
        BaselineRun(
          violations: [stillUnused.fingerprint],
          judgedFiles: const ['lib/main.dart'],
          judgesRule: (rule) => rule != 'unused_code' && rule != 'unused_files',
          checkedEverywhere: const ['unused_code'],
          notChecked: const ['lib/broken.dart'],
        ),
      );

      expect(match.known, {stillUnused.fingerprint});
      expect(match.noLongerMatching, [orphaned]);
      expect(match.notJudged, [inBrokenFile, ofOtherCheck]);
    });

    test('are left alone by a run of the engines alone, whatever files it '
        'judged', () {
      final match = matchBaseline(
        baseline,
        BaselineRun(
          violations: const [],
          judgedFiles: const ['lib/strings.dart', 'lib/old.dart'],
          judgesRule: (rule) => rule != 'unused_code' && rule != 'unused_files',
        ),
      );

      expect(match.noLongerMatching, isEmpty);
    });
  });

  group('a baseline that shrank', () {
    test('does not know a violation that returns: an entry once removed is '
        'gone', () {
      final entry = entryOf(file: 'lib/a.dart');
      final baseline = Baseline(entries: [entry]);

      final whileFixed = matchBaseline(baseline, _run());
      final shrunk = baseline.without(whileFixed.noLongerMatching);
      final afterItReturned = matchBaseline(
        shrunk,
        _run(violations: [entry.fingerprint]),
      );

      expect(shrunk.size, 0);
      expect(afterItReturned.known, isEmpty);
      expect(afterItReturned.newViolations, {entry.fingerprint});
    });
  });

  // The standard analysis command never reports a violation that a
  // suppression hides, so the ordinal of an SDK-lint violation counts the
  // visible ones only: of two violations on identical lines, the second
  // becomes ordinal 0 when the first is suppressed.
  group('two SDK-lint violations on identical lines, both in the '
      'baseline,', () {
    final first = entryOf(file: 'lib/a.dart', rule: 'unused_local_variable');
    final second = entryOf(
      file: 'lib/a.dart',
      rule: 'unused_local_variable',
      ordinal: 1,
    );
    final baseline = Baseline(entries: [first, second]);
    BaselineRun runWith(List<Fingerprint> violations) => BaselineRun(
      violations: violations,
      judgedFiles: const ['lib/a.dart'],
      judgesRule: (rule) => true,
    );

    test('are one known violation and one entry less once one of the two '
        'is suppressed', () {
      final match = matchBaseline(baseline, runWith([first.fingerprint]));

      expect(match.known, {first.fingerprint});
      expect(match.newViolations, isEmpty);
      expect(match.noLongerMatching, [second]);
    });

    test('never make a violation more pass as known: when the suppression '
        'is taken away again, one of the two is new', () {
      final suppressed = matchBaseline(baseline, runWith([first.fingerprint]));
      final shrunk = baseline.without(suppressed.noLongerMatching);

      final match = matchBaseline(
        shrunk,
        runWith([first.fingerprint, second.fingerprint]),
      );

      expect(match.known, hasLength(1));
      expect(match.newViolations, hasLength(1));
    });

    test('never know more violations on such lines than the baseline has '
        'entries for them, however the ordinals shift', () {
      final third = fingerprintOf(
        file: 'lib/a.dart',
        rule: 'unused_local_variable',
        ordinal: 2,
      );

      final match = matchBaseline(
        baseline,
        runWith([first.fingerprint, second.fingerprint, third]),
      );

      expect(match.known, hasLength(baseline.size));
      expect(match.newViolations, {third});
    });
  });
}
