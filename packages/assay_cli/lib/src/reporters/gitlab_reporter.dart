import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/printable.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:crypto/crypto.dart';

/// The GitLab reporter: a result as a code quality report, which GitLab
/// shows in a merge request.
///
/// The report is one JSON array, with every character that a terminal
/// would act on as an escape of the format. It has one entry for each
/// configuration error, each compile error and each violation of the
/// result, in this order, and each entry has the fields GitLab reads:
///
/// - `description`: the message;
/// - `check_name`: the rule, the code of a compile error, or
///   `configuration_error`;
/// - `fingerprint`: the fingerprint of the violation;
/// - `severity`: `blocker` for a compile error and a configuration error,
///   `major` for a violation of a blocking rule and `minor` for one of an
///   advisory rule;
/// - `location`: the path of the file, relative to the project root with
///   forward slashes, and the line the violation begins on. GitLab reads
///   no other place of an entry: the related places of a violation, the
///   other copies of a duplicated region, are named by its message.
///
/// A compile error and a configuration error have no fingerprint of their
/// own, and the format asks for one in every entry: theirs is a digest of
/// what they say and of their position among those that say the same. A
/// configuration error stands on the first line of its options file, and
/// so does a result of an asset check on its file: it is of the file as a
/// whole, an image or another file that is not Dart source, and the format
/// asks every entry for a line.
///
/// The format has no place for what the baseline says of a violation, so
/// the report holds the violations the baseline knows like every other.
/// GitLab compares the reports of two branches by the fingerprints, and a
/// violation that is in both is not new to it. A violation that a
/// suppression hides is left out, and so is what only the gate finds: a new
/// suppression, a configuration change and the growth of the baseline are
/// no code quality violations. Nor is a gate condition, one that failed
/// among them: an entry is a finding at a line of a file, and a condition
/// measures the project or a change as a whole. The console report and the
/// Markdown reporter name it.
final class GitlabReporter implements Reporter {
  /// Creates the reporter.
  const GitlabReporter();

  /// The name of the check under which a configuration error is written.
  static const configurationErrorCheck = 'configuration_error';

  static const _compileErrorKind = 'compile_error';

  static const _encoder = JsonEncoder.withIndent('  ');

  @override
  String report(AssayResult result) {
    final digests = _Digests();
    final entries = [
      for (final error in result.configuration.errors)
        _ofConfigurationError(error, digests),
      for (final error in result.compileErrors) _ofCompileError(error, digests),
      for (final violation in result.violations)
        _Entry(
          description: violation.message,
          checkName: violation.rule,
          fingerprint: violation.fingerprint.published,
          severity: _severityOf(violation.tier),
          path: violation.file,
          line: violation.range.startLine,
        ).toJson(),
    ];
    return '${jsonWithEscapes(_encoder.convert(entries))}\n';
  }

  /// The entry of the configuration error [error], with a fingerprint that
  /// [digests] gives.
  static Map<String, Object?> _ofConfigurationError(
    ResultConfigurationError error,
    _Digests digests,
  ) => _Entry(
    description: [?error.key, error.message].join(': '),
    checkName: configurationErrorCheck,
    fingerprint: digests.of([
      configurationErrorCheck,
      error.file,
      error.key ?? '',
      error.message,
    ]),
    severity: _severityOfWhatIsNotJudged,
    path: error.file,
    line: 1,
  ).toJson();

  /// The entry of the compile error [error], with a fingerprint that
  /// [digests] gives.
  static Map<String, Object?> _ofCompileError(
    CompileError error,
    _Digests digests,
  ) => _Entry(
    description: error.message,
    checkName: error.code,
    fingerprint: digests.of([
      _compileErrorKind,
      error.code,
      error.file,
      error.message,
    ]),
    severity: _severityOfWhatIsNotJudged,
    path: error.file,
    line: error.range.startLine,
  ).toJson();

  /// The severity of a compile error, and of a configuration error: with
  /// either, rules were not applied.
  static const _severityOfWhatIsNotJudged = 'blocker';

  /// The severity that stands for [tier]. This is the one place that maps
  /// the tiers to the severities of the format.
  static String _severityOf(Tier tier) => switch (tier) {
    Tier.blocking => 'major',
    Tier.advisory => 'minor',
  };
}

/// One entry of the report: an issue at a line of a file.
final class _Entry {
  const _Entry({
    required this.description,
    required this.checkName,
    required this.fingerprint,
    required this.severity,
    required this.path,
    required this.line,
  });

  final String description;
  final String checkName;
  final String fingerprint;
  final String severity;
  final String path;
  final int line;

  /// The entry as the format writes it.
  Map<String, Object?> toJson() => {
    'description': description,
    'check_name': checkName,
    'fingerprint': fingerprint,
    'severity': severity,
    'location': {
      'path': path,
      'lines': {'begin': line},
    },
  };
}

/// The fingerprints of the entries of one report that are no violations.
final class _Digests {
  final _seen = <String, int>{};

  /// The fingerprint of the entry that says [parts]: the SHA-256 digest of
  /// the UTF-8 text of the parts and of the position of the entry among
  /// those of the report that say the same, counted from zero, with one NUL
  /// character between each two. No two entries of a report share it.
  String of(List<String> parts) {
    final said = parts.join('\x00');
    final ordinal = _seen.update(said, (count) => count + 1, ifAbsent: () => 0);
    return sha256.convert(utf8.encode('$said\x00$ordinal')).toString();
  }
}
