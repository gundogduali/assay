import 'package:assay/assay.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/result.dart';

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
/// - the rules that are violated, each once, with how often and in which
///   tier, and with its message and its how-to-fix text;
/// - the verdict with the counts, and one line that says what to do next
///   when the judgement fails.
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
  const ConsoleReporter({this.style = ConsoleStyle.plain});

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The column in which the chip of a file stands, unless the path of the
  /// file reaches it.
  static const _chipColumn = 41;

  @override
  String report(AssayResult result) {
    final byFile = _violationsByFile(result.violations);
    final legend = _Legend.of(byFile.values.expand((inFile) => inFile));
    final blocks = [
      _head(result),
      ?style.configurationErrors([
        for (final error in result.configuration.errors)
          (file: error.file, key: error.key, message: error.message),
      ]),
      for (final file in _sorted(result.files, (file) => file.path))
        if (file.status == FileStatus.notJudged)
          _notJudged(file.path, result.compileErrors),
      for (final MapEntry(key: file, value: inFile) in byFile.entries)
        _violationsIn(file, inFile, legend),
      ?_rules(legend),
      [verdict(result), ...?_next(result)].join('\n'),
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
      for (final violation in result.violations) violation.file,
    }.length;
    final counts = errors > 0
        ? [
            ConsoleStyle.count(errors, 'configuration error'),
            'nothing was judged',
          ]
        : [
            '${result.blocking} blocking',
            '${result.advisory} advisory',
            '$withViolations of '
                '${ConsoleStyle.count(result.filesJudged, 'file')}',
            if (result.filesNotJudged > 0)
              '${result.filesNotJudged} not judged',
          ];
    return '$verdict  ${style.joined(counts)}';
  }

  /// The first line, and the rules that are switched off below it.
  String _head(AssayResult result) {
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
        ResultScope.project => files,
        ResultScope.changed => '$files among the changed files',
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

  String _notJudged(String file, List<CompileError> compileErrors) {
    final errors = compileErrors.where((error) => error.file == file).toList()
      ..sort((a, b) => _compareRanges(a.range, b.range));
    final width = _widthOf(errors.map((error) => error.range));
    final chip = style.joined([
      'not judged',
      ConsoleStyle.count(errors.length, 'compile error'),
    ]);
    return [
      style.heading(file, style.red('[$chip]'), column: _chipColumn),
      for (final error in errors) ...[
        '  ${style.red(style.failMark)} ${_place(error.range, width)}  '
            '${error.code}',
        ...style.wrapped(error.message, first: _below(width)),
      ],
    ].join('\n');
  }

  /// The block of the violations [inFile], which are those of [file].
  String _violationsIn(
    String file,
    List<ResultViolation> inFile,
    _Legend legend,
  ) {
    final width = _widthOf(inFile.map((violation) => violation.range));
    return [
      style.heading(file, style.chip('${inFile.length}'), column: _chipColumn),
      for (final violation in inFile) ...[
        '  ${_markOf(violation.tier)} ${_place(violation.range, width)}  '
            '${violation.rule}',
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
    final what = reasons.contains(FailureReason.configurationError)
        // Nothing was judged, so there is nothing else to name.
        ? 'correct the configuration errors'
        : 'fix ${toFix.join(' and ')}';
    return style.wrapped(
      '$what, then run `assay ${result.command}` again.',
      first: '  Next: ',
    );
  }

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
    List<ResultViolation> violations,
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
  static String _below(int width) => ' ' * (width + 6);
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
