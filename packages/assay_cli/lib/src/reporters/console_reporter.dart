import 'package:assay/assay.dart';
import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/gate_text.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/gate_details.dart';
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
/// - the files with violations, each violation by its place and its rule;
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
/// to a changed file, so nothing is left out there: a violation it knows
/// stays in the list, with what the gate says of it.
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
/// The text is drawn in the [style] it is created with.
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
    final byFile = _violationsByFile(_listed(result));
    final legend = _Legend.of(byFile.values.expand((inFile) => inFile));
    final blocks = [
      head(result),
      ?style.configurationErrors([
        for (final error in result.configuration.errors)
          (file: error.file, key: error.key, message: error.message),
      ]),
      for (final file in _sorted(result.files, (file) => file.path))
        if (file.status == FileStatus.notJudged)
          _notJudged(
            file.path,
            result.compileErrors,
            fails: _failsWhenNotCompiling(file, result),
          ),
      for (final MapEntry(key: file, value: inFile) in byFile.entries)
        _violationsIn(file, inFile, legend, result),
      ?_knownNotListed(result),
      ?_rules(legend),
      if (result.gate case final gate?) ...[
        ?_baselineOfTheProject(result),
        ?_baselineGrowth(gate),
        ?_newSuppressions(gate),
        ?_configurationChanges(gate),
      ],
      [
        verdict(result),
        ...?_next(result),
        ...?_removedFromBaseline(result),
        ...?_closing(result),
      ].join('\n'),
    ];
    return '${blocks.join('\n\n')}\n';
  }

  /// The verdict line of [result]: the verdict and the counts, or the
  /// number of configuration errors when nothing was judged.
  String verdict(AssayResult result) {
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
  /// and the number of files judged.
  String head(AssayResult result) {
    final configuration = result.configuration;
    final preset = configuration.preset;
    final files = ConsoleStyle.count(result.filesJudged, 'file');
    final parts = [
      if (preset == null)
        'no preset'
      else if (configuration.presetIsDevelopmentVariant)
        '$preset (development variant)'
      else
        preset,
      ConsoleStyle.count(configuration.rulesOn.length, 'rule'),
      switch (result.scope) {
        ResultScope.project when result.gate != null =>
          '$files in the whole project',
        ResultScope.project => files,
        ResultScope.changed => ConsoleStyle.count(
          result.files
              .where((file) => file.changed && file.status == FileStatus.judged)
              .length,
          'changed file',
        ),
        ResultScope.paths => '$files in the given paths',
      },
    ];
    const switchedOff = 'Rules switched off: ';
    return [
      '${style.bold('assay ${result.command}')}'
          '${style.dim('${style.separator}${style.joined(parts)}')}',
      if (configuration.rulesOff.isNotEmpty)
        ...style.wrapped(
          '$switchedOff${configuration.rulesOff.join(', ')}',
          first: '  ',
          rest: ' ' * (2 + switchedOff.length),
          paint: style.dim,
        ),
    ].join('\n');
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
      ..sort((a, b) => _compareRanges(a.range, b.range));
    final width = _widthOf(errors.map((error) => error.range));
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
        '  ${paint(mark)} ${_place(error.range, width)}  ${error.code}',
        ...style.wrapped(error.message, first: _below(width)),
      ],
    ].join('\n');
  }

  /// Whether the judgement of [result] fails by [file], which does not
  /// compile: the gate at turn end fails by a changed file only.
  static bool _failsWhenNotCompiling(ResultFile file, AssayResult result) =>
      result.scope != ResultScope.changed || file.changed;

  /// The fingerprints of the violations of [result] that the baseline
  /// knows and does not let fail: none at turn end, where the baseline does
  /// not apply to a changed file.
  static Set<Fingerprint> _knownWhereTheBaselineApplies(AssayResult result) =>
      result.scope == ResultScope.changed ? const {} : result.inBaseline;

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
    final listed = switch (result.gate) {
      final gate? => 'listed in ${gate.reportPath}',
      null => 'listed by `assay ${result.command} --no-baseline`',
    };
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
      if (known) blocksAllTheSame ? inBaselineOfChangedFile : inBaseline,
      if (violation.fixAvailable) fixAvailable,
    ];
  }

  /// The block of the violations [inFile], which are those of [file].
  String _violationsIn(
    String file,
    List<ResultViolation> inFile,
    _Legend legend,
    AssayResult result,
  ) {
    final width = _widthOf(inFile.map((violation) => violation.range));
    return [
      style.heading(file, style.chip('${inFile.length}'), column: _chipColumn),
      for (final violation in inFile) ...[
        '  ${_markOf(violation.tier)} ${_place(violation.range, width)}  '
            '${violation.rule}'
            '${[for (final mark in _marksOf(violation, result)) '  ${style.chip(mark)}'].join()}',
        if (legend.of(violation.rule).message == null)
          ...style.wrapped(violation.message, first: _below(width)),
        if (legend.of(violation.rule).howToFix == null)
          ..._fix(violation.howToFix, _below(width)),
      ],
    ].join('\n');
  }

  /// The block of the rules that are violated, or `null` when none is.
  String? _rules(_Legend legend) {
    if (legend.entries.isEmpty) return null;
    final widest = legend.entries
        .map((entry) => entry.rule.length)
        .reduce((widest, width) => width > widest ? width : widest);
    return [
      style.bold('Rules'),
      for (final entry in legend.entries) ...[
        '  ${entry.rule.padRight(widest)}  '
            '${style.chip('${style.times}${entry.count} ${entry.tier.name}')}',
        if (entry.message case final message?)
          ...style.wrapped(message, first: '    '),
        if (entry.howToFix case final howToFix?) ..._fix(howToFix, '    '),
      ],
    ].join('\n');
  }

  /// The block on the baseline of the project judgement of the gate, or
  /// `null` for any other result and where no baseline was consulted: the
  /// size of the baseline, what the run removed from it, and its growth.
  /// The growth is the number of entries added since the commit before the
  /// one that is checked out, and the growth records of the baseline file
  /// where there is no such commit.
  String? _baselineOfTheProject(AssayResult result) {
    final baseline = result.baseline;
    if (baseline == null || !_isProjectJudgement(result)) return null;
    final since = baseline.sincePreviousCommit;
    return [
      '${style.bold('Baseline')}  '
          '${style.chip(_entries(baseline.size))}',
      '  removed in this run: ${switch (baseline.removedNow) {
        0 => 'none',
        1 => '1 entry that no longer matches',
        final removed => '$removed entries that no longer match',
      }}',
      if (since != null)
        '  added since the previous commit ${ConsoleStyle.shortCommit(since.commit)}: '
            '${since.added == 0 ? 'none' : _entries(since.added)}'
      else if (baseline.growth.isEmpty)
        '  growth records: none'
      else ...[
        '  growth records:',
        ...growthRecordRows(baseline.growth, indent: '    '),
      ],
    ].join('\n');
  }

  /// The rows of [records], growth records of a baseline file: each with
  /// its sequence number, its time and the number of entries added, behind
  /// [indent].
  static List<String> growthRecordRows(
    List<BaselineGrowthRecord> records, {
    String indent = '  ',
  }) {
    final width = records
        .map((record) => '${record.seq}'.length)
        .fold(0, (widest, width) => width > widest ? width : widest);
    return [
      for (final record in records)
        '$indent${'${record.seq}'.padLeft(width)}  '
            '${growthTimeText(record.at)}  ${record.added} added',
    ];
  }

  /// Whether [result] is the project judgement of the gate.
  static bool _isProjectJudgement(AssayResult result) =>
      result.gate != null && result.scope == ResultScope.project;

  /// [count] entries, as `1 entry` or `3 entries`.
  static String _entries(int count) =>
      count == 1 ? '1 entry' : '$count entries';

  /// The block of the entries added to the baseline, each under its growth
  /// record, or `null` when there is none: those the change added, at turn
  /// end, and in the project judgement those added since the commit before
  /// the one that is checked out.
  String? _baselineGrowth(GateDetails gate) {
    if (gate.baselineGrowth.isEmpty) return null;
    return [
      _titled('Baseline growth', gate.baselineGrowth.length),
      for (final (:record, :entries) in growthByRecord(
        gate.baselineGrowth,
        gate.growthRecords,
      )) ...[
        '  $record',
        for (final entry in entries) '    ${growthEntryText(entry)}',
      ],
    ].join('\n');
  }

  /// The block of the suppressions the change added, by file, or `null`
  /// when there is none.
  String? _newSuppressions(GateDetails gate) {
    if (gate.newSuppressions.isEmpty) return null;
    final byFile = <String, List<Suppression>>{};
    for (final added in _sorted(gate.newSuppressions, (added) => added.file)) {
      (byFile[added.file] ??= []).add(added.suppression);
    }
    return [
      _titled('New suppressions', gate.newSuppressions.length),
      for (final MapEntry(key: file, value: inFile) in byFile.entries) ...[
        '  $file',
        for (final suppression
            in inFile..sort((a, b) => a.line.compareTo(b.line)))
          '    ${suppressionText(suppression)}',
      ],
    ].join('\n');
  }

  /// The block of the changes the change made to the configuration, or
  /// `null` when there is none.
  String? _configurationChanges(GateDetails gate) {
    if (gate.configurationChanges.isEmpty) return null;
    return [
      _titled('Configuration changes', gate.configurationChanges.length),
      for (final change in gate.configurationChanges)
        '  ${configurationChangeText(change, arrow: style.arrow)}',
    ].join('\n');
  }

  /// The line that heads a block of the gate: [title] and [count].
  String _titled(String title, int count) =>
      '${style.bold(title)}  ${style.chip('$count')}';

  /// The one line that says what to do about a judgement that fails, or
  /// `null` for one that passes.
  List<String>? _next(AssayResult result) {
    final reasons = result.failedBecause;
    if (reasons.isEmpty) return null;
    final toFix = [
      if (reasons.contains(FailureReason.compileError)) 'the compile errors',
      if (reasons.contains(FailureReason.blockingViolation))
        'the blocking violations',
    ];
    final steps = [
      if (toFix.isNotEmpty) 'fix ${toFix.join(' and ')}',
      if (reasons.contains(FailureReason.baselineGrowth))
        'remove the entries added to the baseline',
    ];
    final what = reasons.contains(FailureReason.configurationError)
        // Nothing was judged, so there is nothing else to name.
        ? 'correct the configuration errors'
        : steps.join(' and ');
    final command = [
      'assay ${result.command}',
      if (result.scope == ResultScope.changed) '--scope changed',
    ].join(' ');
    return style.wrapped(
      '$what, then run `$command` again.',
      first: '  Next: ',
    );
  }

  /// The line that says what the run removed from the baseline, or `null`
  /// when it removed nothing: the run changed a file of the project. The
  /// project judgement of the gate says it in its block on the baseline.
  List<String>? _removedFromBaseline(AssayResult result) {
    final baseline = result.baseline;
    if (baseline == null ||
        baseline.removedNow == 0 ||
        _isProjectJudgement(result)) {
      return null;
    }
    final entries = baseline.removedNow == 1
        ? '1 entry that no longer matches'
        : '${baseline.removedNow} entries that no longer match';
    return style.wrapped(
      'Removed $entries from ${baseline.file}.',
      first: '  ',
      paint: style.dim,
    );
  }

  /// The line the project judgement of the gate closes with, or `null` for
  /// any other result.
  List<String>? _closing(AssayResult result) => _isProjectJudgement(result)
      ? style.wrapped(projectJudgementClosing, first: '  ', paint: style.dim)
      : null;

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

  /// The violations of each file, the files in the order of their paths and
  /// the violations of a file in source order.
  static Map<String, List<ResultViolation>> _violationsByFile(
    Iterable<ResultViolation> violations,
  ) {
    final byFile = <String, List<ResultViolation>>{};
    for (final violation in _sorted(violations, (each) => each.file)) {
      (byFile[violation.file] ??= []).add(violation);
    }
    for (final inFile in byFile.values) {
      inFile.sort(_compareViolations);
    }
    return byFile;
  }

  /// In source order, whatever the tier.
  static int _compareViolations(ResultViolation a, ResultViolation b) {
    final byPlace = _compareRanges(a.range, b.range);
    return byPlace != 0 ? byPlace : a.rule.compareTo(b.rule);
  }

  static int _compareRanges(ViolationRange a, ViolationRange b) {
    final byLine = a.startLine.compareTo(b.startLine);
    return byLine != 0 ? byLine : a.startColumn.compareTo(b.startColumn);
  }

  static List<T> _sorted<T>(Iterable<T> items, String Function(T) key) =>
      items.toList()..sort((a, b) => key(a).compareTo(key(b)));

  static String _location(ViolationRange range) =>
      '${range.startLine}:${range.startColumn}';

  static int _widthOf(Iterable<ViolationRange> ranges) => ranges
      .map((range) => _location(range).length)
      .fold(0, (widest, width) => width > widest ? width : widest);

  static String _place(ViolationRange range, int width) =>
      _location(range).padRight(width);

  /// What a line starts with that stands below the name in a row whose
  /// place is [width] wide.
  static String _below(int width) => ' ' * (width + _besideThePlace);

  /// The characters of a row before its name that are not its place: two
  /// spaces, the mark and a space before the place, and two spaces after
  /// it.
  static const _besideThePlace = 6;
}

/// The rules that are violated, each with what is said once for it.
final class _Legend {
  _Legend._(this._byRule);

  /// The legend of [violations], the rules in the order in which
  /// [violations] first names them.
  factory _Legend.of(Iterable<ResultViolation> violations) {
    final byRule = <String, _LegendEntry>{};
    for (final violation in violations) {
      final entry = byRule[violation.rule];
      byRule[violation.rule] = entry == null
          ? _LegendEntry(
              rule: violation.rule,
              tier: violation.tier,
              count: 1,
              message: violation.message,
              howToFix: violation.howToFix,
            )
          : entry.counting(violation);
    }
    return _Legend._(byRule);
  }

  final Map<String, _LegendEntry> _byRule;

  Iterable<_LegendEntry> get entries => _byRule.values;

  /// The entry of the rule named [rule], which is violated.
  _LegendEntry of(String rule) =>
      _byRule[rule] ?? (throw StateError('No violation names `$rule`.'));
}

/// One violated rule in the legend.
final class _LegendEntry {
  const _LegendEntry({
    required this.rule,
    required this.tier,
    required this.count,
    required this.message,
    required this.howToFix,
  });

  final String rule;
  final Tier tier;

  /// How many violations of the rule there are.
  final int count;

  /// The message every violation of the rule has, or `null` when they
  /// differ in it.
  final String? message;

  /// The how-to-fix text every violation of the rule has, or `null` when
  /// they differ in it.
  final String? howToFix;

  /// This entry with [violation] counted in.
  _LegendEntry counting(ResultViolation violation) => _LegendEntry(
    rule: rule,
    tier: tier,
    count: count + 1,
    message: message == violation.message ? message : null,
    howToFix: howToFix == violation.howToFix ? howToFix : null,
  );
}
