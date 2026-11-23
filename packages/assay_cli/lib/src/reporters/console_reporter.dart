import 'package:assay/assay.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/reporters/console_cross_file.dart';
import 'package:assay_cli/src/reporters/console_gate_blocks.dart';
import 'package:assay_cli/src/reporters/console_legend.dart';
import 'package:assay_cli/src/reporters/console_metrics.dart';
import 'package:assay_cli/src/reporters/console_rows.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/gate_text.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The console reporter: a result as text for a person to read.
///
/// It prints, in this order:
///
/// - one line with the command, the adopted preset, the number of rules
///   that are on and the number of files judged, and below it the rules
///   that are switched off, when there are any;
/// - the configuration errors, each with its file and its key;
/// - the files that are not judged, each with its compile errors;
/// - the files with violations, each violation by its place and its rule,
///   a result of an asset check, of a file that has no line, by its rule;
/// - one line with the number of the violations that the baseline knows
///   and the report does not list, and with where they are listed;
/// - the rules that are violated, each once, with how often and in which
///   tier, and with its message and its how-to-fix text;
/// - for the project judgement of the gate against a baseline: the size of
///   the baseline, what the run removed from it, and how it grew, which is
///   the number of entries added since the commit before the one that is
///   checked out, and the growth records of the baseline file where there
///   is no such commit;
/// - for a result of the gate: the entries added to the baseline under
///   their growth records, the suppressions the change added, and the
///   changes it made to the configuration;
/// - the verdict with the counts, one line that says what to do next when
///   the judgement fails, and one that says what the run removed from the
///   baseline when it removed anything and no block above says it.
///
/// A result judged against a baseline lists the violations the baseline
/// does not let pass. Those it knows and lets pass are counted, in the line
/// below the list and in the verdict line, and are not printed one by one:
/// the line names the full report for a result of the gate, and the command
/// that lists them for any other. At turn end the baseline does not apply
/// to a changed file, so no violation of a rule is left out there: one the
/// baseline knows stays in the list, with what the gate says of it. It
/// applies to a result of a cross-file check there as well, which is left
/// out and counted like any other it knows.
///
/// The full report of the gate, which [ConsoleReporter.fullReport] writes,
/// lists every violation, each one the baseline knows marked, and has no
/// such line: nothing in it is cut.
///
/// A result of the gate names its scope in the first line, and the project
/// judgement closes with a line on the files that no turn touched.
///
/// A block with nothing in it is left out, so a clean project is the first
/// line and the verdict. The message and the how-to-fix text of a rule are
/// printed once, with the rule, and not with each violation. Where the
/// violations of one rule differ in either text, each of them carries its
/// own instead. A how-to-fix text that is empty is not printed at all.
///
/// The text is drawn in the [style] it is created with. Whatever comes
/// from what the project holds, a path, a rule, a key or a message, is
/// shown without a character a terminal would act on, and makes no line of
/// its own.
final class ConsoleReporter implements Reporter {
  /// Creates the reporter. It writes in [style], which is the plain form
  /// unless given.
  const ConsoleReporter({this.style = ConsoleStyle.plain})
    : _listsKnown = false;

  /// Creates the reporter of the full report of the gate: it lists the
  /// violations the baseline knows with the others, each marked, and writes
  /// in the plain form.
  const ConsoleReporter.fullReport()
    : style = ConsoleStyle.plain,
      _listsKnown = true;

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// Whether the report lists the violations that the baseline knows and
  /// lets pass.
  final bool _listsKnown;

  /// The column in which the chip of a file stands, unless the path of the
  /// file reaches it.
  static const _chipColumn = 41;

  @override
  String report(AssayResult result) {
    if (result.metrics case final metrics?) {
      return ConsoleMetrics(style).report(result, metrics);
    }
    final byFile = violationsByFile(_listed(result));
    final legend = Legend.of(byFile.values.expand((inFile) => inFile));
    final ofGate = ConsoleGateBlocks(style);
    final blocks = [
      head(result),
      ?style.configurationErrors([
        for (final error in result.configuration.errors)
          (file: error.file, key: error.key, message: error.message),
      ]),
      for (final file in sortedByKey(result.files, (file) => file.path))
        if (file.status == FileStatus.notJudged)
          _notJudged(
            file.path,
            result.compileErrors,
            fails: result.failsByNotJudged(file),
          ),
      for (final MapEntry(key: file, value: inFile) in byFile.entries)
        _violationsIn(file, inFile, legend, result),
      ?_knownNotListed(result),
      ?_rules(legend, result),
      if (result.gate case final gate?) ...[
        ?ofGate.baselineOfTheProject(result),
        ?ofGate.baselineGrowth(gate),
        ?ofGate.newSuppressions(gate),
        ?ofGate.configurationChanges(gate),
      ],
      if (result.checksRun case final report?)
        ?ConsoleCrossFile(style).failedChecks(report),
      _closing(result, ofGate),
    ];
    return '${blocks.join('\n\n')}\n';
  }

  /// The last block of the report of [result]: the verdict, and the lines
  /// below it.
  String _closing(AssayResult result, ConsoleGateBlocks ofGate) => [
    verdict(result),
    ...?ofGate.next(result),
    ...?ofGate.removedFromBaseline(result),
    ...?ofGate.closing(result),
    if (result.crossFile case final report?)
      ConsoleCrossFile(style).took(report),
    if (result.assets case final report?)
      ConsoleCrossFile(style).tookForAssets(report),
  ].join('\n');

  /// The verdict line of [result]: the verdict and the counts, or the
  /// number of configuration errors when nothing was judged. The metric
  /// report has no verdict, and its last line stands in its place.
  String verdict(AssayResult result) {
    if (result.metrics case final metrics?) {
      return ConsoleMetrics(style).closing(result, metrics);
    }
    final verdict = switch (result.verdict) {
      Verdict.pass => style.green('${style.passMark} PASS'),
      Verdict.fail => style.red('${style.failMark} FAIL'),
    };
    final errors = result.configuration.errors.length;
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
    final counts = errors > 0
        ? [
            ConsoleStyle.count(errors, 'configuration error'),
            'nothing was judged',
          ]
        : [
            '${notKnown(Tier.blocking)} blocking',
            '${notKnown(Tier.advisory)} advisory',
            '$withViolations of '
                '${ConsoleStyle.count(result.filesJudged, 'file')}',
            if (result.filesNotJudged > 0)
              '${result.filesNotJudged} not judged',
            if (known.isNotEmpty) '${known.length} $inBaseline',
          ];
    return '$verdict  ${style.joined(counts)}';
  }

  /// The first line of [result], and the rules that are switched off below
  /// it: the command, the adopted preset, the number of rules that are on
  /// and the number of files judged, or at turn end the number of changed
  /// files, of which the verdict line says how many are not judged. For
  /// the result of the cross-file checks or of the asset checks it names
  /// the checks that ran in place of the rules, and the checks that are
  /// switched off.
  String head(AssayResult result) {
    final configuration = result.configuration;
    final preset = configuration.preset;
    final files = ConsoleStyle.count(result.filesJudged, 'file');
    final checksRun = result.checksRun;
    final parts = [
      if (preset == null)
        'no preset'
      else if (configuration.presetIsDevelopmentVariant)
        '${ConsoleStyle.shown(preset)} (development variant)'
      else
        ConsoleStyle.shown(preset),
      if (checksRun != null)
        ConsoleCrossFile.checksRun(checksRun)
      else
        ConsoleStyle.count(configuration.rulesOn.length, 'rule'),
      switch (result.scope) {
        ResultScope.project when result.gate != null =>
          '$files in the whole project',
        ResultScope.project => files,
        // Every changed file, judged or not: what the message of the gate
        // counts under the same name.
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

  /// The block of [file], which is not judged, with its compile errors.
  /// [fails] says whether the judgement fails by it: it does not for a file
  /// that is not a changed file, at turn end.
  String _notJudged(
    String file,
    List<CompileError> compileErrors, {
    required bool fails,
  }) {
    final errors = compileErrors.where((error) => error.file == file).toList()
      ..sort((a, b) => compareRanges(a.range, b.range));
    final width = widthOfPlaces(errors.map((error) => error.range));
    final chip = style.joined([
      'not judged',
      ConsoleStyle.count(errors.length, 'compile error'),
      if (!fails) 'not a changed file',
    ]);
    final paint = fails ? style.red : style.yellow;
    final mark = fails ? style.failMark : style.noticeMark;
    return [
      style.heading(file, paint('[$chip]'), column: _chipColumn),
      for (final error in errors) ...[
        '  ${paint(mark)} ${placeOf(error.range, width)}  '
            '${ConsoleStyle.shown(error.code)}',
        ...style.wrapped(error.message, first: belowTheName(width)),
      ],
    ].join('\n');
  }

  /// The fingerprints of the violations of [result] that the baseline
  /// knows and does not let fail: those it knows among the violations it
  /// applies to. At turn end it applies to no violation of a rule, so they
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

  /// The line on the violations of [result] that the baseline knows and the
  /// report does not list, or `null` when it leaves none out: their number,
  /// and where they are listed. That is the full report for a result of the
  /// gate, and for any other the command that judges without the baseline.
  String? _knownNotListed(AssayResult result) {
    final known = _knownWhereTheBaselineApplies(result).length;
    if (_listsKnown || known == 0) return null;
    final count = ConsoleStyle.count(known, 'known violation');
    final listed = ConsoleStyle.shown(switch (result.gate) {
      final gate? => 'listed in ${gate.reportPath}',
      null => 'listed by `assay ${result.command} --no-baseline`',
    });
    return '${style.yellow('${style.noticeMark} $count')}  '
        '${style.joined([inBaseline, listed])}';
  }

  /// What the gate says of [violation] in particular, in its row.
  static List<String> _marksOf(ResultViolation violation, AssayResult result) {
    final known = result.inBaseline.contains(violation.fingerprint);
    final blocksAllTheSame =
        result.scope == ResultScope.changed &&
        violation.tier == Tier.blocking &&
        violation.source != ViolationSource.crossFile;
    return [
      if (known && blocksAllTheSame)
        inBaselineOfChangedFile
      else if (known)
        inBaseline,
      if (violation.fixAvailable) fixAvailable,
    ];
  }

  /// The block of the violations [inFile], which are those of [file].
  String _violationsIn(
    String file,
    List<ResultViolation> inFile,
    Legend legend,
    AssayResult result,
  ) {
    final width = widthOfPlacesOf(inFile);
    return [
      style.heading(file, style.chip('${inFile.length}'), column: _chipColumn),
      for (final violation in inFile) ...[
        '  ${_markOf(violation.tier)} ${placeInRowOf(violation, width)}'
            '${ConsoleStyle.shown(violation.rule)}'
            '${[for (final mark in _marksOf(violation, result)) '  ${style.chip(mark)}'].join()}',
        if (legend.of(violation.rule).message == null)
          ...style.wrapped(
            violation.message,
            first: belowTheNameOf(violation, width),
          ),
        if (legend.of(violation.rule).howToFix == null)
          ..._fix(violation.howToFix, belowTheNameOf(violation, width)),
      ],
    ].join('\n');
  }

  /// The block of the rules that are violated, or `null` when none is: of
  /// the checks that found something, for the result of the cross-file
  /// checks or of the asset checks, [result].
  String? _rules(Legend legend, AssayResult result) {
    if (legend.entries.isEmpty) return null;
    final names = [
      for (final entry in legend.entries) ConsoleStyle.shown(entry.rule),
    ];
    final widest = names
        .map((name) => name.length)
        .reduce((widest, width) => width > widest ? width : widest);
    return [
      style.bold(result.checksRun == null ? 'Rules' : 'Checks'),
      for (final (index, entry) in legend.entries.indexed) ...[
        '  ${names[index].padRight(widest)}  '
            '${style.chip('${style.times}${entry.count} ${entry.tier.name}')}',
        if (entry.message case final message?)
          ...style.wrapped(message, first: '    '),
        if (entry.howToFix case final howToFix?) ..._fix(howToFix, '    '),
      ],
    ].join('\n');
  }

  /// The rows of [records], growth records of a baseline file: each with
  /// its sequence number, its time and the number of entries added, behind
  /// [indent].
  static List<String> growthRecordRows(
    List<BaselineGrowthRecord> records, {
    String indent = '  ',
  }) => rowsOfGrowthRecords(records, indent: indent);

  /// A how-to-fix text behind the arrow, its first line starting with
  /// [indent]. An empty text is no line: a violation from the standard
  /// analysis command has one when the command gave no correction.
  List<String> _fix(String howToFix, String indent) => howToFix.isEmpty
      ? const []
      : style.wrapped(
          '${style.arrow} $howToFix',
          first: indent,
          rest: '$indent${' ' * (style.arrow.length + 1)}',
          paint: style.dim,
        );

  String _markOf(Tier tier) => switch (tier) {
    Tier.blocking => style.red(style.failMark),
    Tier.advisory => style.yellow(style.noticeMark),
  };
}
