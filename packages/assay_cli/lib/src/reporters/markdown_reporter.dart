import 'package:assay/assay.dart';
import 'package:assay_cli/src/reporters/console_cross_file.dart';
import 'package:assay_cli/src/reporters/console_gate_blocks.dart';
import 'package:assay_cli/src/reporters/console_rows.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/markdown_gate.dart';
import 'package:assay_cli/src/reporters/markdown_text.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The Markdown reporter: a result as one document of GitHub's Markdown,
/// for a person to read where a platform of continuous integration shows
/// one: in the summary of a step of a workflow, or in a comment on a pull
/// request or a merge request.
///
/// It writes, in this order:
///
/// - a heading with the command and the verdict, and below it the scope,
///   the adopted preset, the number of rules that are on, or of the checks
///   that ran, and the number of files;
/// - for a judgement that fails, why, each reason with its name in the
///   result schema, and what to do next;
/// - a table of the violations by tier: on a change those in the changed
///   files apart from the whole-project results, of the cross-file and the
///   project-file checks, and against a baseline the new ones apart from
///   those the baseline knows;
/// - the configuration errors, and the compile errors of the files that
///   are not judged;
/// - for a result of the gate, the gate conditions with the line coverage,
///   the entries the change added to the baseline, the suppressions and the
///   coverage-ignore comments it added, the changes it made to the
///   configuration, and what the person is told of the run besides;
/// - the first [mostViolations] violations that the console report lists,
///   those the baseline does not let pass, blocking ones first, each by its
///   place, its tier, its rule and its message, which names its related
///   places, the other copies of a duplicated region, where it has any;
///   then how many more there are, and for the gate where its full report
///   is.
///
/// A list of the configuration errors, of the compile errors or of what
/// the gate found besides shows its first ten, and its heading counts all
/// of them.
///
/// Every text that comes from what a project holds is written as
/// [markdownText] writes it, so that no message, path or rule breaks a
/// table, opens markup, mentions a person or turns into a link, and none
/// carries a character a terminal acts on. The document holds
/// [markdownMost] characters at most, so that it fits into a comment on
/// GitHub: the violations that do not fit are left out and counted with
/// those beyond the first [mostViolations], and a document that would be
/// longer all the same is cut at the end of a line, and says so.
///
/// A report file is written whole: given the summary of a step of GitHub
/// Actions, it takes the place of what the same step wrote there before.
final class MarkdownReporter implements Reporter {
  /// Creates the reporter.
  const MarkdownReporter();

  /// The most violations the report lists.
  static const mostViolations = 50;

  static const _violationHeading = ['Place', 'Tier', 'Rule', 'Message'];

  @override
  String report(AssayResult result) {
    final listed = _listed(result);
    final blocks = [
      ..._head(result),
      _counts(result),
      ?_configurationErrors(result),
      ?_compileErrors(result),
      if (result.gate case final gate?) ...MarkdownGate(gate).blocks,
    ];
    String document(List<String> rows) {
      final parts = [
        ...blocks,
        ?_violations(listed, rows),
        ?_closing(result, leftOut: listed.length - rows.length),
      ];
      return '${parts.join('\n\n')}\n';
    }

    // Without a row of the violations the document holds everything else
    // and its longest closing line: the rows go into the room that is left.
    final rows = _rowsThatFit(
      listed,
      room: markdownMost - document(const []).length,
    );
    return markdownCapped(document(rows));
  }

  /// The heading of [result], the line of what it judged below it, and
  /// for a judgement that fails why and what to do next.
  static List<String> _head(AssayResult result) {
    final verdict = switch (result.verdict) {
      Verdict.pass => 'PASS',
      Verdict.fail => 'FAIL',
    };
    final next = ConsoleGateBlocks.nextOf(result);
    return [
      '## assay ${result.command}: $verdict',
      _judged(result),
      if (result.failedBecause case final reasons when reasons.isNotEmpty)
        [
          'Fails because of:',
          '',
          for (final reason in reasons)
            '- ${_reasonText(reason)} (`${reason.key}`)',
        ].join('\n'),
      if (next != null)
        'Next: ${markdownText(next.what)}, then run '
            '${markdownCode(next.command)} again.',
    ];
  }

  /// What [reason] is, in the list of why a judgement fails.
  static String _reasonText(FailureReason reason) => switch (reason) {
    FailureReason.blockingViolation => 'blocking violations',
    FailureReason.advisoryViolation =>
      'advisory violations, as `assay.gate.fail_on_advisory` asks',
    FailureReason.compileError => 'files that do not compile',
    FailureReason.baselineGrowth => 'entries added to the baseline',
    FailureReason.configurationError => 'configuration errors',
    FailureReason.gateCondition => 'gate conditions that are not met',
  };

  /// The line of what [result] judged: its scope, the adopted preset, the
  /// number of rules that are on, or of the checks that ran, and the
  /// number of files: on a change of the changed files.
  static String _judged(AssayResult result) {
    final configuration = result.configuration;
    final preset = configuration.preset;
    final checksRun = result.checksRun;
    final notJudged = result.filesNotJudged;
    final files = switch (result.scope) {
      ResultScope.changed => ConsoleStyle.count(
        result.files.where((file) => file.changed).length,
        'changed file',
      ),
      ResultScope.project || ResultScope.paths =>
        '${ConsoleStyle.count(result.filesJudged, 'file')} judged',
    };
    return [
      'Scope: ${_scopeText(result.scope)}',
      switch (preset) {
        null => 'no preset',
        _ when configuration.presetIsDevelopmentVariant =>
          'preset: ${markdownText(preset)} (development variant)',
        _ => 'preset: ${markdownText(preset)}',
      },
      if (checksRun != null)
        ConsoleCrossFile.checksRun(checksRun)
      else
        ConsoleStyle.count(configuration.rulesOn.length, 'rule'),
      [files, if (notJudged > 0) '$notJudged not judged'].join(', '),
    ].join(' - ');
  }

  /// What [scope] is, in the line of what a judgement judged.
  static String _scopeText(ResultScope scope) => switch (scope) {
    ResultScope.project => 'whole project',
    ResultScope.changed => 'changed files',
    ResultScope.paths => 'given paths',
  };

  /// The table of the violations of [result] by tier.
  static String _counts(AssayResult result) {
    int count(bool Function(ResultViolation) among, Tier tier) => result
        .violations
        .where((violation) => violation.tier == tier && among(violation))
        .length;
    return markdownTable(
      const ['Violations', 'Blocking', 'Advisory'],
      [
        for (final (name, among) in _countedRows(result))
          [
            name,
            '${count(among, Tier.blocking)}',
            '${count(among, Tier.advisory)}',
          ],
      ],
      alignedRight: const {1, 2},
    );
  }

  /// The rows of the table of the violations of [result], each with which
  /// violations it counts: on a change, those in the changed files and the
  /// whole-project results, of the cross-file and project-file checks, these
  /// by what the baseline says of them where one was consulted; against a
  /// baseline elsewhere, the new ones and those it knows; else all of them.
  static List<_CountedRow> _countedRows(AssayResult result) {
    final byBaseline = _byBaseline(result);
    if (result.scope != ResultScope.changed) return byBaseline;
    bool ofTheProject(ResultViolation violation) =>
        violation.source.isWholeProject;
    return [
      ('In the changed files', (each) => !ofTheProject(each)),
      for (final (name, among) in byBaseline)
        (
          name == _all
              ? 'In the whole project'
              : 'In the whole project, ${name.toLowerCase()}',
          (each) => ofTheProject(each) && among(each),
        ),
    ];
  }

  /// The rows that count the violations of [result] by what the baseline
  /// says of them, where one was consulted: the new ones and those it
  /// knows; else the one row of all of them.
  static List<_CountedRow> _byBaseline(AssayResult result) =>
      result.baseline != null || result.inBaseline.isNotEmpty
      ? [
          ('New', (each) => !_isKnown(result, each)),
          ('In the baseline', (each) => _isKnown(result, each)),
        ]
      : [(_all, (_) => true)];

  /// The name of the row that counts every violation.
  static const _all = 'All';

  /// Whether the baseline applies to [violation], one of [result], and
  /// knows it: such a one fails nothing, and the report counts it and does
  /// not list it.
  static bool _isKnown(AssayResult result, ResultViolation violation) =>
      result.baselineAppliesTo(violation) &&
      result.inBaseline.contains(violation.fingerprint);

  /// The block of the configuration errors of [result], or `null` where
  /// there is none.
  static String? _configurationErrors(AssayResult result) => markdownList(
    'Configuration errors',
    result.configuration.errors,
    heading: const ['File', 'Key', 'Message'],
    cellsOf: (error) => [
      markdownText(error.file),
      markdownText(error.key ?? '-'),
      markdownText(error.message),
    ],
  );

  /// The block of the compile errors of [result], those in the files the
  /// judgement fails by first, or `null` where there is none. On a change
  /// one in a file that is not a changed file fails nothing, and says so.
  static String? _compileErrors(AssayResult result) {
    final notFailing = {
      for (final file in result.files)
        if (!result.failsByNotJudged(file)) file.path,
    };
    final errors = [
      for (final failing in const [true, false])
        for (final error in result.compileErrors)
          if (notFailing.contains(error.file) != failing) error,
    ];
    return markdownList(
      'Compile errors',
      errors,
      heading: const ['Place', 'Code', 'Message'],
      cellsOf: (error) => [
        markdownText('${error.file}:${error.range.startLine}'),
        markdownText(
          notFailing.contains(error.file)
              ? '${error.code} (not a changed file)'
              : error.code,
        ),
        markdownText(error.message),
      ],
    );
  }

  /// The violations of [result] that the report lists, as the console
  /// report lists them: all but those the baseline knows where it applies;
  /// those of blocking rules first, each tier by file and place.
  static List<ResultViolation> _listed(AssayResult result) {
    final listed = [
      for (final violation in result.violations)
        if (!_isKnown(result, violation)) violation,
    ];
    return [
      for (final tier in const [Tier.blocking, Tier.advisory])
        for (final inFile in violationsByFile(listed).values)
          ...inFile.where((violation) => violation.tier == tier),
    ];
  }

  /// The rows of the first of [listed] that fit in [room] characters, the
  /// first [mostViolations] at most, each with the line break before it.
  static List<String> _rowsThatFit(
    List<ResultViolation> listed, {
    required int room,
  }) {
    var left = room;
    final rows = <String>[];
    for (final violation in listed.take(mostViolations)) {
      final row = markdownRow(_cellsOf(violation));
      if (row.length + 1 > left) break;
      left -= row.length + 1;
      rows.add(row);
    }
    return rows;
  }

  /// The block of the violations [listed], with [rows], or `null` where
  /// there is none.
  static String? _violations(List<ResultViolation> listed, List<String> rows) {
    if (listed.isEmpty) return null;
    return [
      '### Violations (${listed.length})',
      '',
      markdownTable(_violationHeading, const []),
      ...rows,
    ].join('\n');
  }

  /// The cells of the row of [violation]: its place, its tier, its rule and
  /// its message. A violation of its file as a whole has no line.
  static List<String> _cellsOf(ResultViolation violation) => [
    markdownText(
      violation.isOfWholeFile
          ? violation.file
          : '${violation.file}:${violation.range.startLine}',
    ),
    violation.tier.name,
    markdownText(violation.rule),
    markdownText(violation.message),
  ];

  /// The line the report closes with, where it has one: how many of the
  /// violations it lists it left out, [leftOut], and for the gate where the
  /// full report is.
  static String? _closing(AssayResult result, {required int leftOut}) {
    final more = '+$leftOut more';
    return switch (result.gate) {
      final gate? when leftOut > 0 =>
        '$more; full report: ${markdownCode(gate.reportPath)}',
      final gate? => 'Full report: ${markdownCode(gate.reportPath)}',
      null when leftOut > 0 => '$more; the console report lists every one.',
      null => null,
    };
  }
}

/// A row of the table of the violations: its name, and which violations
/// it counts.
typedef _CountedRow = (String, bool Function(ResultViolation violation));
