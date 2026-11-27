import 'package:assay/assay.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_cross_file.dart';
import 'package:assay_cli/src/reporters/console_gate_blocks.dart';
import 'package:assay_cli/src/reporters/console_grouped_view.dart';
import 'package:assay_cli/src/reporters/console_legend.dart';
import 'package:assay_cli/src/reporters/console_metrics.dart';
import 'package:assay_cli/src/reporters/console_page.dart';
import 'package:assay_cli/src/reporters/console_result_head.dart';
import 'package:assay_cli/src/reporters/console_rows.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_violations.dart';
import 'package:assay_cli/src/reporters/gate_text.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The console reporter: a result as text for a person to read, in titled
/// boxes of one width.
///
/// It draws, in this order:
///
/// - the head, titled with the command: the adopted preset, the number of
///   rules that are on, or the checks that ran, the number of files judged
///   with their scope, and the rules or the checks that are switched off,
///   when there are any;
/// - the configuration errors, each with its file and its key;
/// - the files that are not judged, each with its compile errors;
/// - the violations, under the file each is in, each by its place, its
///   rule, its tier and what the gate says of it; a result of a file as a
///   whole, as an asset check gives, has no line;
/// - for each rule whose violations name related places, the other copies
///   of a duplicated region, a box of its own that groups the places they
///   connect, see [GroupedView];
/// - the rules that are violated, each once, with how often and in which
///   tier, and with its message and its how-to-fix text;
/// - for the project judgement of the gate against a baseline: the size of
///   the baseline, what the run removed from it, and how it grew, which is
///   the number of entries added since the commit before the one that is
///   checked out, and the growth records of the baseline file where there
///   is no such commit;
/// - for a result of the gate: the entries added to the baseline under
///   their growth records, the suppressions and the coverage-ignore
///   comments the change added, the changes it made to the configuration,
///   and the gate conditions with the line coverage;
/// - for a run of whole-project checks, the checks that failed and what
///   they did not judge;
/// - the verdict with the counts, the number of the violations that the
///   baseline knows and the report does not list with where they are
///   listed, what to do next when the judgement fails, what the run removed
///   from the baseline when it removed anything and no box above says it,
///   and for the project judgement of the gate a line on the files that no
///   change touched;
/// - below it, for a run of whole-project checks, what it read and how long
///   it took.
///
/// A result judged against a baseline lists the violations the baseline
/// does not let pass. Those it knows and lets pass are counted in the
/// verdict and are not listed one by one: the verdict names the full
/// report for a result of the gate, and the command that lists them for
/// any other. On a change the baseline does not apply to a changed file,
/// so no violation of a rule is left out there: one the baseline knows
/// stays in the list, with what the gate says of it. It applies to a
/// whole-project result there as well, of a cross-file or a project-file
/// check, which is left out and counted like any other it knows.
///
/// The full report of the gate, which [ConsoleReporter.fullReport] writes,
/// lists every violation, each one the baseline knows marked, and has no
/// such count of what it leaves out: nothing in it is cut.
///
/// A box with nothing in it is left out, so a clean project is the head
/// and the verdict. The message and the how-to-fix text of a rule are
/// printed once, with the rule, and not with each violation. Where the
/// violations of one rule differ in either text, each of them carries its
/// own instead. A how-to-fix text that is empty is not printed at all.
///
/// The text is drawn in the [style] it is created with, and every box is
/// [width] columns wide; no line is wider. Whatever comes from what the
/// project holds, a path, a rule, a key or a message, is shown without a
/// character a terminal would act on, and makes no line of its own.
final class ConsoleReporter implements Reporter {
  /// Creates the reporter. It writes in [style], which is the plain form
  /// unless given, and its boxes are [width] columns wide, the width of a
  /// page that is no terminal unless given.
  const ConsoleReporter({
    this.style = ConsoleStyle.plain,
    this.width = ConsolePage.notTerminalWidth,
  }) : _listsKnown = false;

  /// Creates the reporter of the full report of the gate: it lists the
  /// violations the baseline knows with the others, each marked, and writes
  /// in the plain form, as wide as a page that is no terminal.
  const ConsoleReporter.fullReport()
    : style = ConsoleStyle.plain,
      width = ConsolePage.notTerminalWidth,
      _listsKnown = true;

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The columns of each box of the report.
  final int width;

  /// Whether the report lists the violations that the baseline knows and
  /// lets pass.
  final bool _listsKnown;

  @override
  String report(AssayResult result) {
    if (result.metrics case final metrics?) {
      return ConsoleMetrics(
        ConsolePage(style, width: width),
      ).report(result, metrics);
    }
    final page = ConsolePage(style, width: width);
    final (:grouped, :inRows) = _byView(_listed(result).toList());
    final byFile = violationsByFile(inRows);
    final legend = Legend.of(byFile.values.expand((inFile) => inFile));
    final files = ViolationBoxes(style, result);
    final head = ResultHead(style);
    return page.drawn(
      [
        head.box(result),
        ?head.configurationErrors([
          for (final error in result.configuration.errors)
            (file: error.file, key: error.key, message: error.message),
        ]),
        ?files.notJudged(),
        ?files.violations(byFile, legend),
        for (final ofRule in grouped) GroupedView(style, result).box(ofRule),
        ?legendBox(
          style,
          legend,
          result.checksRun == null ? 'Rules' : 'Checks',
        ),
        ...ConsoleGateBlocks(style).boxesOf(result),
        if (result.checksRun case final report?)
          ...ConsoleCrossFile(style).boxesOf(report),
        _verdictBox(result),
      ],
      below: [
        for (final line in ConsoleCrossFile(style).belowTheVerdict(result))
          ...page.lines([Span(line, paint: style.dim)]),
      ],
    );
  }

  /// [listed], the violations the report lists, apart by how they are
  /// shown: those of each rule whose violations name related places, in
  /// a grouped view of the rule, the rules in the order of their names;
  /// and the others, in rows.
  static ({List<List<ResultViolation>> grouped, List<ResultViolation> inRows})
  _byView(List<ResultViolation> listed) {
    final byRule = <String, List<ResultViolation>>{};
    for (final violation in listed) {
      (byRule[violation.rule] ??= []).add(violation);
    }
    final grouped = {
      for (final MapEntry(key: rule, value: ofRule) in byRule.entries)
        if (GroupedView.groups(ofRule)) rule: ofRule,
    };
    return (
      grouped: [
        for (final rule in grouped.keys.toList()..sort()) ?grouped[rule],
      ],
      inRows: [
        for (final violation in listed)
          if (!grouped.containsKey(violation.rule)) violation,
      ],
    );
  }

  /// The box of the verdict of [result]: its counts, what the report does
  /// not list, what to do next, what the run removed from the baseline and
  /// the closing line of the project judgement, each where there is one.
  ConsoleBox _verdictBox(AssayResult result) {
    final passes = result.verdict == Verdict.pass;
    return ConsoleBox(
      passes ? '${style.passMark} PASS' : '${style.failMark} FAIL',
      [
        BoxText.of(style.joined(_counts(result))),
        ?_knownNotListed(result),
        if (ConsoleGateBlocks.next(result) case final next?)
          BoxText([
            Span(style.arrow),
            Span(next),
          ], hanging: style.arrow.length + 1),
        if (ConsoleGateBlocks.removedFromBaseline(result) case final removed?)
          BoxText.of(removed, paint: style.dim),
        if (ConsoleGateBlocks.closing(result) case final closing?)
          BoxText.of(closing, paint: style.dim),
      ],
      tone: passes ? BoxTone.inOrder : BoxTone.failing,
    );
  }

  /// The verdict line of [result]: the verdict and the counts, or the
  /// number of configuration errors when nothing was judged, as standard
  /// error and the GitHub reporter write it. The metric report has no
  /// verdict, and its last line stands in its place.
  String verdict(AssayResult result) {
    if (result.metrics case final metrics?) {
      return ConsoleMetrics(
        ConsolePage(style, width: width),
      ).closing(result, metrics);
    }
    final verdict = switch (result.verdict) {
      Verdict.pass => style.green('${style.passMark} PASS'),
      Verdict.fail => style.red('${style.failMark} FAIL'),
    };
    return '$verdict  ${style.joined(_counts(result))}';
  }

  /// The counts of the verdict of [result]: of the blocking and the
  /// advisory violations, of the files with violations among those judged,
  /// of the files not judged, and of the violations the baseline knows
  /// where it applies; or the number of configuration errors when nothing
  /// was judged.
  List<String> _counts(AssayResult result) {
    final errors = result.configuration.errors.length;
    if (errors > 0) {
      return [
        ConsoleStyle.count(errors, 'configuration error'),
        'nothing was judged',
      ];
    }
    final withViolations = {
      for (final violation in _listed(result)) violation.file,
    }.length;
    // Where the baseline applies, what it knows is counted apart.
    final known = _knownWhereTheBaselineApplies(result);
    int notKnown(Tier tier) => result.violations
        .where(
          (violation) =>
              violation.tier == tier && !known.contains(violation.fingerprint),
        )
        .length;
    return [
      '${notKnown(Tier.blocking)} blocking',
      '${notKnown(Tier.advisory)} advisory',
      '$withViolations of ${ConsoleStyle.count(result.filesJudged, 'file')}',
      if (result.filesNotJudged > 0) '${result.filesNotJudged} not judged',
      if (known.isNotEmpty) '${known.length} $inBaseline',
    ];
  }

  /// The first line of [result], and the rules that are switched off below
  /// it, as the commands write a line of a result that is not a report:
  /// the command, the adopted preset, the number of rules that are on and
  /// the number of files judged, or on a change the number of changed
  /// files. For the result of the cross-file checks or of the asset checks
  /// it names the number of checks that ran in place of the rules, and the
  /// checks that are switched off.
  String head(AssayResult result) {
    final configuration = result.configuration;
    final files = ConsoleStyle.count(result.filesJudged, 'file');
    final checksRun = result.checksRun;
    final parts = [
      if (configuration.preset == null)
        'no preset'
      else
        ConsoleStyle.shown(ResultHead.presetText(result)),
      if (checksRun != null)
        ConsoleCrossFile.checksRun(checksRun)
      else
        ConsoleStyle.count(configuration.rulesOn.length, 'rule'),
      switch (result.scope) {
        ResultScope.project when result.gate != null =>
          '$files in the whole project',
        ResultScope.project => files,
        // Every changed file, judged or not.
        ResultScope.changed => ConsoleStyle.count(
          result.files.where((file) => file.changed).length,
          'changed file',
        ),
        ResultScope.paths => '$files in the given paths',
      },
    ];
    return [
      '${style.bold('assay ${result.command}')}'
          '${style.dim('${style.separator}${style.joined(parts)}')}',
      ..._switchedOff(result),
    ].join('\n');
  }

  /// The lines below the first line of [result] that name the rules that
  /// are switched off, or for the result of the cross-file checks or of
  /// the asset checks the checks; none when nothing is.
  List<String> _switchedOff(AssayResult result) {
    final checksRun = result.checksRun;
    final (label, off) = checksRun == null
        ? ('Rules switched off: ', result.configuration.rulesOff)
        : ('Checks switched off: ', ConsoleCrossFile.switchedOff(checksRun));
    if (off.isEmpty) return const [];
    return style.wrapped(
      '$label${off.join(', ')}',
      first: '  ',
      rest: ' ' * (2 + label.length),
      paint: style.dim,
    );
  }

  /// The fingerprints of the violations of [result] that the baseline
  /// knows and does not let fail: those it knows among the violations it
  /// applies to. On a change it applies to no violation of a rule, so they
  /// are the results of the cross-file checks that it knows.
  static Set<Fingerprint> _knownWhereTheBaselineApplies(AssayResult result) => {
    for (final violation in result.violations)
      if (result.baselineAppliesTo(violation) &&
          result.inBaseline.contains(violation.fingerprint))
        violation.fingerprint,
  };

  /// The violations of [result] that the report lists: every one in the
  /// full report of the gate, and else those that the baseline does not
  /// let pass.
  Iterable<ResultViolation> _listed(AssayResult result) {
    if (_listsKnown) return result.violations;
    final known = _knownWhereTheBaselineApplies(result);
    return result.violations.where(
      (violation) => !known.contains(violation.fingerprint),
    );
  }

  /// The row on the violations of [result] that the baseline knows and the
  /// report does not list, or `null` when it leaves none out: their number,
  /// and where they are listed. That is the full report for a result of the
  /// gate, and for any other the command that judges without the baseline.
  BoxText? _knownNotListed(AssayResult result) {
    final known = _knownWhereTheBaselineApplies(result).length;
    if (_listsKnown || known == 0) return null;
    final count = ConsoleStyle.count(known, 'known violation');
    final listed = switch (result.gate) {
      final gate? => 'listed in ${gate.reportPath}',
      null => 'listed by `assay ${result.command} --no-baseline`',
    };
    return BoxText([
      Span('${style.noticeMark} $count', paint: style.yellow),
      Span(style.joined([inBaseline, listed]), gap: 2),
    ]);
  }
}
