import 'package:assay/assay.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/result.dart';

/// The console reporter: a result as text for a person to read.
///
/// It prints by file. The files that do not compile come first, each with
/// its compile errors; then the files with violations, the blocking ones
/// before the advisory ones in each. A closing summary line names the scope,
/// the verdict, the counts and the rules that are switched off.
///
/// For a result whose configuration is in error it prints the configuration
/// errors, each with its file and its key, and a summary line that says that
/// nothing was judged.
final class ConsoleReporter implements Reporter {
  /// Creates the reporter. It writes colour only when [colour] is set, which
  /// is for a terminal.
  const ConsoleReporter({this.colour = false});

  /// Whether the text carries colour.
  final bool colour;

  @override
  String report(AssayResult result) {
    final blocks = [
      ?_configurationErrors(result.configuration.errors),
      for (final file in _sorted(result.files, (file) => file.path))
        if (file.status == FileStatus.notJudged)
          _notJudged(file.path, result.compileErrors),
      for (final file in _sorted(result.files, (file) => file.path))
        if (file.status == FileStatus.judged)
          ?_violationsIn(file.path, result.violations),
      summary(result),
    ];
    return '${blocks.join('\n\n')}\n';
  }

  /// The block of [errors], or `null` when there is none.
  String? _configurationErrors(List<ResultConfigurationError> errors) {
    if (errors.isEmpty) return null;
    return [
      for (final error in errors)
        [
          _paint('configuration error', _red),
          error.file,
          ?error.key,
          error.message,
        ].join(': '),
    ].join('\n');
  }

  String _notJudged(String file, List<CompileError> compileErrors) {
    final errors = compileErrors.where((error) => error.file == file).toList()
      ..sort((a, b) => _compareRanges(a.range, b.range));
    final width = _widthOf(errors.map((error) => error.range));
    return [
      '${_paint(file, _bold)}: not judged, it does not compile',
      for (final error in errors)
        '  ${_place(error.range, width)}  '
            '${_paint('compile error', _red)}  ${error.code}  '
            '${error.message}',
    ].join('\n');
  }

  /// The block of the violations in [file], or `null` when it has none.
  String? _violationsIn(String file, List<ResultViolation> violations) {
    final inFile =
        violations.where((violation) => violation.file == file).toList()
          ..sort(_compareViolations);
    if (inFile.isEmpty) return null;
    final width = _widthOf(inFile.map((violation) => violation.range));
    return [
      _paint(file, _bold),
      for (final violation in inFile) ...[
        '  ${_place(violation.range, width)}  '
            '${_paint(violation.tier.name, _colourOf(violation.tier))}  '
            '${violation.rule}  ${violation.message}',
        '  ${' ' * width}  ${_paint('fix: ${violation.howToFix}', _dim)}',
      ],
    ].join('\n');
  }

  /// The summary line of [result]: the command, the scope and the verdict,
  /// with the counts and the rules that are switched off, or with the
  /// number of configuration errors when nothing was judged.
  String summary(AssayResult result) {
    final scope = switch (result.scope) {
      ResultScope.project => 'the project',
      ResultScope.paths => 'the given paths',
    };
    final verdict = switch (result.verdict) {
      Verdict.pass => _paint('pass', _green),
      Verdict.fail => _paint('fail', _red),
    };
    final errors = result.configuration.errors.length;
    if (errors > 0) {
      return '${result.command} of $scope: $verdict. '
          '${_count(errors, 'configuration error')}, so nothing was judged.';
    }
    final rulesOff = result.configuration.rulesOff;
    return '${result.command} of $scope: $verdict. '
        '${result.blocking} blocking, ${result.advisory} advisory; '
        '${_count(result.filesJudged, 'file')} judged, '
        '${result.filesNotJudged} not judged; '
        'rules switched off: ${rulesOff.isEmpty ? 'none' : rulesOff.join(', ')}.';
  }

  /// Blocking before advisory, then in source order.
  static int _compareViolations(ResultViolation a, ResultViolation b) {
    final byTier = a.tier.index.compareTo(b.tier.index);
    if (byTier != 0) return byTier;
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

  static String _count(int count, String noun) =>
      count == 1 ? '1 $noun' : '$count ${noun}s';

  static String _colourOf(Tier tier) => switch (tier) {
    Tier.blocking => _red,
    Tier.advisory => _yellow,
  };

  String _paint(String text, String code) =>
      colour ? '$_escape[${code}m$text$_escape[0m' : text;

  static const _escape = '\x1B';
  static const _bold = '1';
  static const _dim = '2';
  static const _red = '31';
  static const _green = '32';
  static const _yellow = '33';
}
