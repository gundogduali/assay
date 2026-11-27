import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_cross_file.dart';
import 'package:assay_cli/src/reporters/console_fields.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/cross_file_report.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The boxes the console report starts with: the head, with the command,
/// the preset, the rules or the checks and the files, and the
/// configuration errors.
final class ResultHead {
  /// Creates the boxes, drawn in [style].
  const ResultHead(this.style);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The head of [result], titled with its command: the adopted preset,
  /// the number of rules that are on, or for a run of whole-project checks
  /// the checks that ran, and the number of files judged, on a change the
  /// number of changed files, of which the verdict says how many are not
  /// judged; and the rules or the checks that are switched off, where any
  /// is.
  ConsoleBox box(AssayResult result) {
    final configuration = result.configuration;
    final checksRun = result.checksRun;
    final off = checksRun == null
        ? configuration.rulesOff
        : ConsoleCrossFile.switchedOff(checksRun);
    final ran = checksRun?.namesWith(CrossFileCheckStatus.ran);
    return ConsoleBox('assay ${result.command}', [
      fieldTable(style, [
        field('Preset', presetText(result)),
        if (ran == null)
          field('Rules', '${configuration.rulesOn.length}')
        else
          field('Checks', ran.isEmpty ? 'none' : ran.join(', ')),
        field('Files', _filesText(result)),
        if (off.isNotEmpty)
          field('Switched off', off.join(', '), paint: style.dim),
      ]),
    ]);
  }

  /// The head of [result], a result of the metric report, titled with its
  /// command: the adopted preset and the number of files measured, or in
  /// the given paths.
  ConsoleBox measuredBox(AssayResult result) =>
      ConsoleBox('assay ${result.command}', [
        fieldTable(style, [
          field('Preset', presetText(result)),
          field('Files', _filesText(result)),
        ]),
      ]);

  /// The adopted preset of [result], and whether it is the development
  /// variant.
  static String presetText(AssayResult result) {
    final configuration = result.configuration;
    return switch (configuration.preset) {
      null => 'none',
      final preset when configuration.presetIsDevelopmentVariant =>
        '$preset (development variant)',
      final preset => preset,
    };
  }

  /// The files of [result]: how many were judged, and of which scope.
  static String _filesText(AssayResult result) {
    final judged = '${result.filesJudged}';
    return switch (result.scope) {
      ResultScope.project when result.gate != null =>
        '$judged in the whole project',
      ResultScope.project => judged,
      // Every changed file, judged or not.
      ResultScope.changed =>
        '${result.files.where((file) => file.changed).length} changed',
      ResultScope.paths => '$judged in the given paths',
    };
  }

  /// The box of the configuration errors [errors], or `null` where there
  /// is none: each by its options file and its key, with its message
  /// below.
  ConsoleBox? configurationErrors(
    Iterable<({String file, String? key, String message})> errors,
  ) {
    if (errors.isEmpty) return null;
    return ConsoleBox(
      '${style.failMark} Configuration errors',
      [
        for (final (index, error) in errors.indexed) ...[
          if (index > 0) const BoxGap(),
          BoxText([
            Span([error.file, ?error.key].join(': '), paint: style.bold),
          ]),
          BoxText([Span(error.message)], indent: 2),
        ],
      ],
      right: '${errors.length}',
      tone: BoxTone.failing,
    );
  }
}
