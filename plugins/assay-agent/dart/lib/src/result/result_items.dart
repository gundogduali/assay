import 'package:assay_agent/src/result/json_fields.dart';
import 'package:assay_agent/src/result/result_kinds.dart';

/// Where in its file something is: the lines and the columns where it
/// starts and ends, each counted from 1.
final class ResultRange {
  /// Reads the range in [fields].
  ResultRange.read(JsonFields fields)
    : startLine = fields.whole('startLine'),
      startColumn = fields.whole('startColumn'),
      endLine = fields.whole('endLine'),
      endColumn = fields.whole('endColumn');

  /// The line and the column where it starts.
  final int startLine;
  final int startColumn;

  /// The line and the column where it ends.
  final int endLine;
  final int endColumn;
}

/// One file of a result, with its status.
final class ResultFile {
  /// Reads the file in [fields].
  ResultFile.read(JsonFields fields)
    : path = fields.text('path'),
      changed = fields.flag('changed'),
      status = fields.oneOf('status', FileStatus.values, (it) => it.key),
      notJudgedBecause = fields.texts('notJudgedBecause');

  /// The path of the file relative to the project root, with forward
  /// slashes.
  final String path;

  /// Whether it is one of the changed files.
  final bool changed;

  /// Whether rules were applied to it.
  final FileStatus status;

  /// Why it is not judged: the codes of its compile errors.
  final List<String> notJudgedBecause;
}

/// A compile error of a file that is not judged.
final class CompileError {
  /// Reads the compile error in [fields].
  CompileError.read(JsonFields fields)
    : file = fields.text('file'),
      range = ResultRange.read(fields.object('range')),
      code = fields.text('code'),
      message = fields.text('message');

  /// The path of its file relative to the project root.
  final String file;

  /// Where it is in its file.
  final ResultRange range;

  /// The code the analyzer gives it.
  final String code;

  /// What the analyzer says of it.
  final String message;
}

/// A violation of a rule, or a result of a cross-file or a project-file
/// check.
final class ResultViolation {
  /// Reads the violation in [fields].
  ResultViolation.read(JsonFields fields)
    : rule = fields.text('rule'),
      source = fields.oneOf('source', ViolationSource.values, (it) => it.key),
      tier = fields.oneOf('tier', Tier.values, (it) => it.key),
      file = fields.text('file'),
      range = ResultRange.read(fields.object('range')),
      message = fields.text('message'),
      howToFix = fields.text('howToFix'),
      fingerprint = fields.text('fingerprint'),
      baseline = fields.textOrNull('baseline'),
      inBaseline = fields.flag('inBaseline'),
      inMark = fields.flagIfThere('inMark'),
      fixAvailable = fields.flag('fixAvailable');

  /// The name of the rule or of the check.
  final String rule;

  /// What found it.
  final ViolationSource source;

  /// Whether it fails the gate.
  final Tier tier;

  /// The path of its file relative to the project root.
  final String file;

  /// Where it is in its file.
  final ResultRange range;

  /// What the rule says of it.
  final String message;

  /// How to fix it; empty where the rule does not say.
  final String howToFix;

  /// The published form of its fingerprint, which tells it from every
  /// other violation also after the code around it has moved.
  final String fingerprint;

  /// What the baseline says of it, where a baseline applies to it.
  final String? baseline;

  /// Whether the baseline holds it.
  final bool inBaseline;

  /// Whether it is a whole-project result, of a cross-file or a
  /// project-file check, that stood at the start of the change it is
  /// judged since; `null` where the result does not say.
  final bool? inMark;

  /// Whether a fix removes it.
  final bool fixAvailable;
}

/// An error of the configuration.
final class ConfigurationError {
  /// Reads the configuration error in [fields].
  ConfigurationError.read(JsonFields fields)
    : file = fields.text('file'),
      key = fields.textOrNull('key'),
      message = fields.text('message');

  /// The options file it is in.
  final String file;

  /// The key it is under, where it is under one.
  final String? key;

  /// What is wrong.
  final String message;
}

/// One change of the configuration that the change under judgement made.
final class ConfigurationChange {
  /// Reads the configuration change in [fields].
  ConfigurationChange.read(JsonFields fields)
    : key = fields.text('key'),
      before = fields.value('before'),
      after = fields.value('after');

  /// The key of the entry, its parts joined by dots.
  final String key;

  /// The value before the change as JSON holds it; `null` when the entry
  /// was not there.
  final Object? before;

  /// The value after the change as JSON holds it; `null` when the entry
  /// is gone.
  final Object? after;
}

/// A suppression that the change under judgement added.
final class NewSuppression {
  /// Reads the new suppression in [fields].
  NewSuppression.read(JsonFields fields)
    : file = fields.text('file'),
      line = fields.whole('line'),
      column = fields.whole('column'),
      scope = fields.oneOf('scope', SuppressionScope.values, (it) => it.key),
      codes = fields.texts('codes'),
      justified = fields.flag('justified'),
      identity = fields.text('identity');

  /// The path of its file relative to the project root.
  final String file;

  /// The line and the column of the comment.
  final int line;
  final int column;

  /// How much it covers.
  final SuppressionScope scope;

  /// The codes it names.
  final List<String> codes;

  /// Whether a justification stands with it.
  final bool justified;

  /// What it is recognised by again after the code around it has moved.
  final String identity;
}

/// A coverage-ignore comment that the change under judgement added: a
/// comment that takes lines out of the line coverage, as the `coverage`
/// package honours it.
final class NewCoverageIgnore {
  /// Reads the new coverage-ignore comment in [fields].
  NewCoverageIgnore.read(JsonFields fields)
    : file = fields.text('file'),
      line = fields.whole('line'),
      column = fields.whole('column'),
      kind = fields.oneOf('kind', CoverageIgnoreKind.values, (it) => it.key),
      identity = fields.text('identity');

  /// The path of its file relative to the project root.
  final String file;

  /// The line and the column of the comment.
  final int line;
  final int column;

  /// What it takes out of the line coverage.
  final CoverageIgnoreKind kind;

  /// What it is recognised by again after the code around it has moved.
  final String identity;
}

/// An entry that the change added to the baseline.
final class GrowthEntry {
  /// Reads the entry in [fields].
  GrowthEntry.read(JsonFields fields)
    : fingerprint = fields.text('fingerprint'),
      rule = fields.text('rule'),
      file = fields.text('file'),
      addedIn = fields.wholeOrNull('addedIn');

  /// The published form of the fingerprint of the entry.
  final String fingerprint;

  /// The rule of the entry.
  final String rule;

  /// The file of the entry.
  final String file;

  /// The number of the growth record it was added in; `null` for an entry
  /// without one.
  final int? addedIn;
}

/// A growth record of the baseline: one addition of entries to it.
final class GrowthRecord {
  /// Reads the record in [fields].
  GrowthRecord.read(JsonFields fields)
    : seq = fields.whole('seq'),
      at = _timeOf(fields),
      added = fields.whole('added');

  /// The number of the record.
  final int seq;

  /// When the entries were added.
  final DateTime at;

  /// How many entries were added.
  final int added;

  static DateTime _timeOf(JsonFields fields) =>
      DateTime.tryParse(fields.text('at')) ??
      (throw ResultFormatException('`${fields.place}.at` is not a time.'));
}

/// The change under judgement: where its files came from, the changed
/// files with a digest of what each holds, and the deleted files.
final class ResultChange {
  /// Reads the change in [fields].
  ResultChange.read(JsonFields fields)
    : from = fields.text('from'),
      files = [
        for (final file in fields.objects('files'))
          (path: file.text('path'), sha256: file.textOrNull('sha256')),
      ],
      deleted = fields.texts('deleted'),
      separateRepositories = fields.texts('separateRepositories');

  /// Where the changed files came from, in a sentence.
  final String from;

  /// Each changed file with the SHA-256 digest of what it holds; `null`
  /// for a file whose content is not known.
  final List<({String path, String? sha256})> files;

  /// The deleted files.
  final List<String> deleted;

  /// The separate repositories inside the project.
  final List<String> separateRepositories;
}

/// The counts of a result.
final class ResultSummary {
  /// Reads the counts in [fields].
  ResultSummary.read(JsonFields fields)
    : filesJudged = fields.whole('filesJudged'),
      filesNotJudged = fields.whole('filesNotJudged'),
      blocking = fields.whole('blocking'),
      advisory = fields.whole('advisory'),
      newSuppressions = fields.whole('newSuppressions'),
      newCoverageIgnores = fields.whole('newCoverageIgnores'),
      inBaseline = fields.whole('inBaseline'),
      crossFile = fields.whole('crossFile');

  /// How many files were judged, and how many were not.
  final int filesJudged;
  final int filesNotJudged;

  /// How many blocking and advisory violations there are.
  final int blocking;
  final int advisory;

  /// How many suppressions the change added.
  final int newSuppressions;

  /// How many coverage-ignore comments the change added.
  final int newCoverageIgnores;

  /// How many violations the baseline holds.
  final int inBaseline;

  /// How many results of the cross-file checks there are.
  final int crossFile;
}
