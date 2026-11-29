import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_legend.dart';
import 'package:assay_cli/src/reporters/console_rows.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// The boxes of the console report that list the files: the files that
/// are not judged, with their compile errors, and the violations, under
/// the file each is in.
final class ViolationBoxes {
  /// Creates the boxes of [result], drawn in [style].
  const ViolationBoxes(this.style, this.result);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The result the boxes are of.
  final AssayResult result;

  /// The index of the column of the names, the rule of a violation and the
  /// code of a compile error, under which a message stands.
  static const _names = 2;

  /// The box of the violations [byFile], those of each file, or `null`
  /// where there is none. A row has the mark of what fails the judgement,
  /// a blocking violation and an advisory one where the gate fails on
  /// advisory violations, or of what is only reported, the place, the
  /// rule, the tier and what the gate says of the violation; a violation
  /// of a file as a whole has no line. Where the violations of one rule
  /// differ in their message or their how-to-fix text, which [legend]
  /// says, each has its own below its row.
  ConsoleBox? violations(
    Map<String, List<ResultViolation>> byFile,
    Legend legend,
  ) {
    if (byFile.isEmpty) return null;
    final count = byFile.values.fold(0, (sum, inFile) => sum + inFile.length);
    return ConsoleBox('Violations', [
      ConsoleTable(_columns('Rule'), [
        for (final (index, MapEntry(key: file, value: inFile))
            in byFile.entries.indexed) ...[
          if (index > 0) const GapRow(),
          _fileRow(file, [
            Span(
              ConsoleStyle.count(inFile.length, 'violation'),
              paint: style.dim,
              gap: 2,
            ),
          ]),
          for (final violation in inFile) ..._rowsOf(violation, legend),
        ],
      ]),
    ], right: '$count in ${ConsoleStyle.count(byFile.length, 'file')}');
  }

  /// The rows of [violation], and below it its message and its how-to-fix
  /// text where [legend] has none for its rule.
  List<TableRow> _rowsOf(ResultViolation violation, Legend legend) {
    final blocks = result.blocks(violation);
    final paint = blocks ? style.red : style.yellow;
    final entry = legend.of(violation.rule);
    return [
      CellRow([
        Span(blocks ? style.failMark : style.noticeMark, paint: paint),
        Span(
          violation.isOfWholeFile
              ? style.noLine
              : '${violation.range.startLine}:${violation.range.startColumn}',
        ),
        Span(violation.rule),
        Span(violation.tier.name, paint: paint),
        Span(style.joined(marksOf(violation, result)), paint: style.dim),
      ]),
      if (entry.message == null)
        TextRow([Span(violation.message)], under: _names),
      if (entry.howToFix == null && violation.howToFix.isNotEmpty)
        TextRow(
          fixSpans(style, violation.howToFix),
          under: _names,
          hanging: style.arrow.length + 1,
        ),
    ];
  }

  /// The box of the files of [result] that are not judged, each with its
  /// compile errors, or `null` where every file is judged. A file that is
  /// not a changed file, on a change, does not make the judgement fail,
  /// and is marked as what makes nothing fail.
  ConsoleBox? notJudged() => _unjudged(
    'Not judged',
    'not judged',
    result.failsByNotJudged,
    whyNotFailing: 'not a changed file',
  );

  /// The box of the files of [result], a result of the metric report,
  /// that are not measured, each with its compile errors, or `null` where
  /// every file is measured. A file not measured makes nothing fail.
  ConsoleBox? notMeasured() =>
      _unjudged('Not measured', 'not measured', (file) => false);

  /// The box titled [title] of the files of [result] that are not judged,
  /// each said to be [state], with its compile errors, or `null` where
  /// every file is judged. A file that [fails] says does not make the
  /// judgement fail is marked as what makes nothing fail, and said to be
  /// [whyNotFailing] where it is given.
  ConsoleBox? _unjudged(
    String title,
    String state,
    bool Function(ResultFile file) fails, {
    String? whyNotFailing,
  }) {
    final files = [
      for (final file in sortedByKey(result.files, (file) => file.path))
        if (file.status == FileStatus.notJudged) file,
    ];
    if (files.isEmpty) return null;
    return ConsoleBox(title, [
      ConsoleTable(_columns('Code'), [
        for (final (index, file) in files.indexed) ...[
          if (index > 0) const GapRow(),
          ..._notJudgedRows(
            file,
            fails: fails(file),
            facts: (errors) => [
              state,
              ConsoleStyle.count(errors, 'compile error'),
              if (!fails(file)) ?whyNotFailing,
            ],
          ),
        ],
      ]),
    ], right: ConsoleStyle.count(files.length, 'file'));
  }

  /// The rows of [file], which is not judged: its sub-heading with the
  /// [facts] of its number of compile errors, and its compile errors,
  /// marked as what makes the judgement fail where it [fails].
  List<TableRow> _notJudgedRows(
    ResultFile file, {
    required bool fails,
    required List<String> Function(int errors) facts,
  }) {
    final errors =
        result.compileErrors.where((error) => error.file == file.path).toList()
          ..sort((a, b) => compareRanges(a.range, b.range));
    final paint = fails ? style.red : style.yellow;
    final mark = fails ? style.failMark : style.noticeMark;
    return [
      _fileRow(file.path, [
        Span(style.joined(facts(errors.length)), paint: paint, gap: 2),
      ]),
      for (final error in errors) ...[
        CellRow([
          Span(mark, paint: paint),
          Span('${error.range.startLine}:${error.range.startColumn}'),
          Span(error.code),
        ]),
        TextRow([Span(error.message)], under: _names),
      ],
    ];
  }

  /// The columns of a table of rows of a file: the mark, the place, the
  /// name, headed [name], the tier, and what is said of the row.
  static List<TableColumn> _columns(String name) => [
    const TableColumn(''),
    const TableColumn('Line'),
    TableColumn(name),
    if (name == 'Rule') ...const [
      TableColumn('Tier'),
      TableColumn('', flexible: true),
    ],
  ];

  /// The sub-heading of [file], with [facts] behind its path.
  TextRow _fileRow(String file, List<Span> facts) =>
      TextRow([Span(file, paint: style.bold), ...facts]);
}

/// [howToFix] behind the arrow, as secondary text.
List<Span> fixSpans(ConsoleStyle style, String howToFix) => [
  Span(style.arrow, paint: style.dim),
  Span(howToFix, paint: style.dim),
];
