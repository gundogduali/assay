import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/gate/delivered_record.dart';
import 'package:assay_cli/src/result/result.dart';

/// What a message of the gate is composed from: what the gate judged and
/// what it decided.
final class GateMessageParts {
  /// Creates the parts of one message.
  const GateMessageParts({
    required this.scope,
    required this.failedBecause,
    required this.configurationErrors,
    required this.files,
    required this.compileErrors,
    required this.violations,
    required this.inBaseline,
    required this.baselineGrowth,
    required this.growthRecords,
    required this.newSuppressions,
    required this.configurationChanges,
    required this.reportPath,
  });

  /// What the gate judged: the changed files or the project.
  final ResultScope scope;

  /// The ways in which the gate fails; empty when it passes.
  final List<FailureReason> failedBecause;

  /// Every configuration error.
  final List<ResultConfigurationError> configurationErrors;

  /// The files of the result, each with its status and whether it is a
  /// changed file.
  final List<ResultFile> files;

  /// The compile errors of the files that are not judged.
  final List<CompileError> compileErrors;

  /// The violations of the result, the results of the cross-file checks
  /// among them.
  final List<ResultViolation> violations;

  /// The fingerprints of the violations that the baseline knows.
  final Set<Fingerprint> inBaseline;

  /// The entries the change added to the baseline.
  final List<BaselineGrowthEntry> baselineGrowth;

  /// The growth records that [baselineGrowth] belongs to.
  final List<BaselineGrowthRecord> growthRecords;

  /// The suppressions the change added.
  final List<NewSuppression> newSuppressions;

  /// The changes the change made to the configuration.
  final List<ConfigurationChange> configurationChanges;

  /// The path of the full report, relative to the project root.
  final String reportPath;
}

/// Composes the message of the gate for an agent from [parts], and returns
/// it with the session's record of what was delivered, brought up to date
///.
///
/// The message is plain text in a fixed order: a head line with the verdict,
/// the scope and the counts, and below it what to do next; the compile
/// errors of the files that are not judged; the blocking violations by
/// file; baseline growth; the new suppressions and the configuration
/// changes; the advisory violations; the whole-project results; and a foot
/// line with the path of the full report. A part with nothing in it is left
/// out. The message and the how-to-fix text of a rule are said once, with
/// the first violation of the rule, and again only where they differ.
///
/// The text is never longer than [GateMessage.budget]. The head and the
/// foot are always there. The parts between them take the budget in their
/// order: a part that does not fit is cut to a count of what was left out,
/// and every part keeps at least its heading, which holds its count.
///
/// A gate that fails says everything, whether or not it was delivered
/// before. A gate that passes says only what [delivered] does not hold: the
/// advisory violations, new suppressions, configuration changes and
/// whole-project results that are new in the session. When there is none,
/// the message is not to be handed over.
///
/// What the message covered is recorded as delivered, also what it covered
/// only by a count of what was left out: the count and the path of the full
/// report were handed over.
({GateMessage message, DeliveredRecord delivered}) composeGateMessage(
  GateMessageParts parts,
  DeliveredRecord delivered,
) => _Composer(parts, delivered).compose();

final class _Composer {
  _Composer(this.parts, this.delivered);

  final GateMessageParts parts;
  final DeliveredRecord delivered;

  /// The messages and the how-to-fix texts already said, each with its
  /// rule.
  final Set<(String, String, String)> _said = {};

  bool get _atTurnEnd => parts.scope == ResultScope.changed;

  bool get _passes => parts.failedBecause.isEmpty;

  ({GateMessage message, DeliveredRecord delivered}) compose() {
    final sections = [
      for (final section in _sections())
        if (_passes) section.onlyNew(delivered) else section,
    ].where((section) => section.items.isNotEmpty).toList();
    final head = [
      _headLine(),
      _next(anythingNew: sections.isNotEmpty),
    ].join('\n');
    final foot = [
      if (!_atTurnEnd)
        'Files that no turn touched are judged only here, in the project '
            'judgement: the gate at turn end judges the changed files.',
      'Full report: ${parts.reportPath}',
    ].join('\n');

    // What the text holds besides the sections: the head, the foot and the
    // blank line between them.
    var used = head.length + _blankLine + foot.length;
    final texts = <String>[];
    for (final (index, section) in sections.indexed) {
      final later = sections
          .skip(index + 1)
          .fold(0, (sum, section) => sum + _blankLine + section.leastLength);
      final text = section.within(
        GateMessage.budget - used - _blankLine - later,
        _said,
      );
      texts.add(text);
      used += _blankLine + text.length;
    }

    return (
      message: GateMessage(
        text: [head, ...texts, foot].join('\n\n'),
        deliver: !_passes || sections.isNotEmpty,
      ),
      delivered: delivered.adding([
        for (final section in sections)
          for (final item in section.items) ?item.key,
      ]),
    );
  }

  /// The length of what stands between two parts of the text.
  static const _blankLine = 2;

  String _headLine() {
    final verdict = _passes ? 'PASS' : 'FAIL';
    final scope = _atTurnEnd ? 'changed files' : 'project';
    final errors = parts.configurationErrors.length;
    final notJudged = parts.files.where(_failsWhenNotCompiling).length;
    final counts = errors > 0
        ? [_count(errors, 'configuration error'), 'nothing is judged reliably']
        : [
            '${_blocking.length} blocking',
            '${_advisory.length} advisory',
            if (notJudged > 0) '${_count(notJudged, 'file')} not judged',
            if (!_atTurnEnd && parts.inBaseline.isNotEmpty)
              '${parts.inBaseline.length} in the baseline',
            if (_atTurnEnd && parts.baselineGrowth.isNotEmpty)
              '${_count(parts.baselineGrowth.length, 'baseline entry', 'baseline entries')} '
                  'added',
            if (parts.newSuppressions.isNotEmpty)
              _count(parts.newSuppressions.length, 'new suppression'),
            if (parts.configurationChanges.isNotEmpty)
              _count(parts.configurationChanges.length, 'configuration change'),
            if (_wholeProjectCount > 0)
              _count(_wholeProjectCount, 'whole-project result'),
            if (_atTurnEnd)
              _count(
                parts.files.where((file) => file.changed).length,
                'changed file',
              )
            else
              _count(parts.files.length, 'file'),
          ];
    return 'assay gate: $verdict - scope: $scope - ${counts.join(', ')}';
  }

  /// The one statement of what to do next.
  String _next({required bool anythingNew}) {
    if (_passes) {
      return anythingNew
          ? 'Next: nothing is required. What follows is new in this session '
                'and does not fail the gate.'
          : 'Nothing new to hand over.';
    }
    final reasons = parts.failedBecause;
    final toFix = [
      if (reasons.contains(FailureReason.compileError)) 'the compile errors',
      if (reasons.contains(FailureReason.blockingViolation))
        'the blocking violations',
    ];
    final steps = [
      if (reasons.contains(FailureReason.configurationError))
        'correct the configuration errors',
      if (toFix.isNotEmpty) 'fix ${toFix.join(' and ')}',
      if (reasons.contains(FailureReason.baselineGrowth))
        'remove the entries added to the baseline',
    ];
    final what = steps.length == 1
        ? steps.single
        : '${steps.take(steps.length - 1).join(', ')}, and ${steps.last}';
    return _atTurnEnd
        ? 'Next: $what. The gate judges the changed files again when the '
              'turn ends.'
        : 'Next: $what, then run `assay gate` again.';
  }

  /// The parts between the head and the foot, in their fixed order.
  List<_Section> _sections() {
    final notJudged = parts.files.where(_failsWhenNotCompiling).length;
    return [
      _Section(
        'Configuration errors',
        items: [
          for (final error in parts.configurationErrors)
            _Item.of([
              [error.file, ?error.key].join(': '),
              '  ${error.message}',
            ]),
        ],
      ),
      _Section(
        'Compile errors',
        note:
            '${_count(notJudged, 'file')} not judged; rules are applied to a '
            'file once it compiles',
        items: [
          for (final error in _sortedErrors(_failingCompileErrors))
            _Item.of([_compileErrorLine(error)], group: error.file),
        ],
      ),
      _Section(
        'Blocking violations',
        items: [
          for (final violation in _sortedViolations(_blocking))
            _ViolationItem(
              violation,
              marks: [
                if (_atTurnEnd &&
                    parts.inBaseline.contains(violation.fingerprint))
                  'in the baseline; blocks because its file was changed',
              ],
            ),
        ],
      ),
      if (_atTurnEnd)
        _Section(
          'Baseline growth',
          note:
              'only a person adds entries to the baseline; remove them from '
              'the baseline file and fix the violations',
          items: _growthItems(),
        ),
      _Section(
        'New suppressions',
        deliverable: true,
        items: [
          for (final added in _sortedSuppressions())
            _Item.of(
              [_suppressionLine(added.suppression)],
              group: added.file,
              key: 'suppression:${added.identity}',
            ),
        ],
      ),
      _Section(
        'Configuration changes',
        deliverable: true,
        items: [
          for (final change in parts.configurationChanges)
            _Item.of(
              [
                '  ${change.key}: ${_valueOf(change.before)} -> '
                    '${_valueOf(change.after)}',
              ],
              key:
                  'configuration:${change.key}:${jsonEncode(change.before)}:'
                  '${jsonEncode(change.after)}',
            ),
        ],
      ),
      _Section(
        _atTurnEnd
            ? 'Advisory violations in changed files'
            : 'Advisory violations',
        note: 'they do not fail the gate',
        deliverable: true,
        items: [
          for (final violation in _sortedViolations(_advisory))
            _ViolationItem(violation, key: violation.fingerprint.published),
        ],
      ),
      _Section(
        'Whole project',
        note: _atTurnEnd
            ? 'also in files the change did not touch; they do not fail the '
                  'gate'
            : 'results of the cross-file checks; they do not fail the gate',
        deliverable: true,
        items: [
          for (final violation in _sortedViolations(_crossFile))
            _ViolationItem(violation, key: violation.fingerprint.published),
          for (final error in _sortedErrors(_reportedCompileErrors))
            _Item.of(
              [_compileErrorLine(error)],
              group: '${error.file} (does not compile)',
              key: 'compile_error:${error.file}:${error.code}:${error.message}',
            ),
        ],
      ),
    ];
  }

  /// Whether [file] does not compile and fails the gate by it: any such
  /// file in the project judgement, a changed file at turn end.
  bool _failsWhenNotCompiling(ResultFile file) =>
      file.status == FileStatus.notJudged && (!_atTurnEnd || file.changed);

  late final Set<String> _failingFiles = {
    for (final file in parts.files.where(_failsWhenNotCompiling)) file.path,
  };

  /// The compile errors that fail the gate.
  Iterable<CompileError> get _failingCompileErrors =>
      parts.compileErrors.where((error) => _failingFiles.contains(error.file));

  /// The compile errors that are only reported: those in files the change
  /// did not touch.
  Iterable<CompileError> get _reportedCompileErrors =>
      parts.compileErrors.where((error) => !_failingFiles.contains(error.file));

  /// Whether the baseline takes [violation] out of the message: it never
  /// does for a violation of a rule in a changed file.
  bool _isKnown(ResultViolation violation) =>
      parts.inBaseline.contains(violation.fingerprint) &&
      (!_atTurnEnd || violation.source == ViolationSource.crossFile);

  Iterable<ResultViolation> get _ofRules => parts.violations.where(
    (violation) =>
        violation.source != ViolationSource.crossFile && !_isKnown(violation),
  );

  late final List<ResultViolation> _blocking = _ofRules
      .where((violation) => violation.tier == Tier.blocking)
      .toList();

  late final List<ResultViolation> _advisory = _ofRules
      .where((violation) => violation.tier == Tier.advisory)
      .toList();

  late final List<ResultViolation> _crossFile = parts.violations
      .where(
        (violation) =>
            violation.source == ViolationSource.crossFile &&
            !_isKnown(violation),
      )
      .toList();

  int get _wholeProjectCount =>
      _crossFile.length + _reportedCompileErrors.length;

  /// The entries added to the baseline, each under its growth record: the
  /// records given first, then those an entry names and none was given
  /// for, and last the entries without a stamp.
  List<_Item> _growthItems() {
    final records = {for (final record in parts.growthRecords) record.seq};
    int rank(BaselineGrowthEntry entry) => switch (entry.addedIn) {
      null => 2,
      final seq when records.contains(seq) => 0,
      _ => 1,
    };
    final entries = parts.baselineGrowth.indexed.toList()
      ..sort((a, b) {
        final byRank = rank(a.$2).compareTo(rank(b.$2));
        if (byRank != 0) return byRank;
        final bySeq = (a.$2.addedIn ?? 0).compareTo(b.$2.addedIn ?? 0);
        return bySeq != 0 ? bySeq : a.$1.compareTo(b.$1);
      });
    String headingOf(int? seq) {
      if (seq == null) return 'no growth record';
      for (final record in parts.growthRecords) {
        if (record.seq == seq) {
          return 'growth record $seq of '
              '${record.at.toUtc().toIso8601String()}, '
              '${_count(record.added, 'entry', 'entries')} added';
        }
      }
      return 'growth record $seq';
    }

    return [
      for (final (_, entry) in entries)
        _Item.of([
          '  ${entry.file}: ${entry.rule}',
        ], group: headingOf(entry.addedIn)),
    ];
  }

  List<NewSuppression> _sortedSuppressions() =>
      parts.newSuppressions.toList()..sort((a, b) {
        final byFile = a.file.compareTo(b.file);
        if (byFile != 0) return byFile;
        final byLine = a.suppression.line.compareTo(b.suppression.line);
        return byLine != 0
            ? byLine
            : a.suppression.column.compareTo(b.suppression.column);
      });

  static String _suppressionLine(Suppression suppression) {
    final form = switch (suppression.scope) {
      SuppressionScope.line => 'ignore',
      SuppressionScope.file => 'ignore_for_file',
    };
    final justified = suppression.isJustified
        ? 'justified'
        : 'no justification';
    return '  ${suppression.line} $form: ${suppression.codes.join(', ')} - '
        '$justified';
  }

  static String _compileErrorLine(CompileError error) =>
      '  ${error.range.startLine}:${error.range.startColumn} ${error.code}: '
      '${error.message}';

  static String _valueOf(Object? value) =>
      value == null ? '(not set)' : jsonEncode(value);

  /// In the order of the files, and in source order in each.
  static List<ResultViolation> _sortedViolations(
    Iterable<ResultViolation> violations,
  ) => violations.toList()
    ..sort((a, b) {
      final byFile = a.file.compareTo(b.file);
      if (byFile != 0) return byFile;
      final byPlace = _compareRanges(a.range, b.range);
      return byPlace != 0 ? byPlace : a.rule.compareTo(b.rule);
    });

  static List<CompileError> _sortedErrors(Iterable<CompileError> errors) =>
      errors.toList()..sort((a, b) {
        final byFile = a.file.compareTo(b.file);
        if (byFile != 0) return byFile;
        final byPlace = _compareRanges(a.range, b.range);
        return byPlace != 0 ? byPlace : a.code.compareTo(b.code);
      });

  static int _compareRanges(ViolationRange a, ViolationRange b) {
    final byLine = a.startLine.compareTo(b.startLine);
    return byLine != 0 ? byLine : a.startColumn.compareTo(b.startColumn);
  }
}

/// [count] of what [one] names, as `1 file` or `3 files`; [many] is the
/// plural where it is not [one] with an s.
String _count(int count, String one, [String? many]) =>
    count == 1 ? '1 $one' : '$count ${many ?? '${one}s'}';

/// One part of the message between the head and the foot: a heading with
/// the count of its items, and the items.
final class _Section {
  _Section(
    this.title, {
    required this.items,
    this.note,
    this.deliverable = false,
    this.onlyNewItems = false,
  });

  final String title;

  /// What the heading says after the count.
  final String? note;

  /// Whether a gate that passes hands the items over, each once in a
  /// session.
  final bool deliverable;

  /// Whether [items] are only those not delivered before.
  final bool onlyNewItems;

  final List<_Item> items;

  /// This part as a gate that passes says it: with the items that
  /// [delivered] does not hold, and with none when the part is one that
  /// only a failing gate says.
  _Section onlyNew(DeliveredRecord delivered) => _Section(
    title,
    note: note,
    deliverable: deliverable,
    onlyNewItems: true,
    items: [
      if (deliverable)
        for (final item in items)
          if (item.key case final key? when !delivered.contains(key)) item,
    ],
  );

  String get _heading {
    final count = '${items.length}${onlyNewItems ? ' new' : ''}';
    return '$title ($count)${note == null ? '' : ' - $note'}';
  }

  /// The line that stands for the [count] last items when they do not fit.
  static String _leftOut(int count) => '  +$count more in the full report';

  /// The length of the part when none of its items fits: its heading and
  /// the count of what was left out.
  int get leastLength => _heading.length + 1 + _leftOut(items.length).length;

  /// The text of the part in no more than [budget] characters, as long as
  /// [leastLength] fits in it: the heading, the items in their order as far
  /// as they fit, and a count of those left out.
  ///
  /// [said] holds what earlier items said of their rules, and is given what
  /// the items of this text say.
  String within(int budget, Set<(String, String, String)> said) {
    final lines = [_heading];
    var used = _heading.length;
    String? group;
    var fitted = 0;
    for (final item in items) {
      final (lines: itemLines, :saying) = item.render(said);
      final added = [
        if (item.group case final heading? when heading != group) heading,
        ...itemLines,
      ];
      final length = added.fold(0, (sum, line) => sum + 1 + line.length);
      final left = items.length - fitted - 1;
      final forTheRest = left == 0 ? 0 : 1 + _leftOut(left).length;
      if (used + length + forTheRest > budget) break;
      lines.addAll(added);
      used += length;
      said.addAll(saying);
      group = item.group;
      fitted++;
    }
    if (fitted < items.length) lines.add(_leftOut(items.length - fitted));
    return lines.join('\n');
  }
}

/// One item of a part of the message.
abstract base class _Item {
  const _Item({this.group, this.key});

  /// An item of the fixed [lines].
  factory _Item.of(List<String> lines, {String? group, String? key}) =
      _FixedItem;

  /// The line the item stands under, with the items next to it that have
  /// the same: a file, or a growth record. `null` for an item that stands
  /// under none.
  final String? group;

  /// What the session's record of what was delivered holds the item by;
  /// `null` for an item that only a failing gate says.
  final String? key;

  /// The lines of the item after [said] was said, and what they say of its
  /// rule in turn.
  ({List<String> lines, List<(String, String, String)> saying}) render(
    Set<(String, String, String)> said,
  );
}

final class _FixedItem extends _Item {
  const _FixedItem(this.lines, {super.group, super.key});

  final List<String> lines;

  @override
  ({List<String> lines, List<(String, String, String)> saying}) render(
    Set<(String, String, String)> said,
  ) => (lines: lines, saying: const []);
}

/// A violation: its place and its rule, with the message and the how-to-fix
/// text of the rule unless they were said before.
final class _ViolationItem extends _Item {
  _ViolationItem(this.violation, {this.marks = const [], super.key})
    : super(group: violation.file);

  final ResultViolation violation;

  /// What is said of this violation in particular, in its line.
  final List<String> marks;

  @override
  ({List<String> lines, List<(String, String, String)> saying}) render(
    Set<(String, String, String)> said,
  ) {
    final message = ('message', violation.rule, violation.message);
    final fix = ('fix', violation.rule, violation.howToFix);
    final saysMessage = !said.contains(message);
    final saysFix = violation.howToFix.isNotEmpty && !said.contains(fix);
    final all = [
      if (violation.source == ViolationSource.sdk) 'sdk',
      if (violation.fixAvailable) 'fix available',
      ...marks,
    ];
    final place = '${violation.range.startLine}:${violation.range.startColumn}';
    return (
      lines: [
        '  $place ${violation.rule}'
            '${[for (final mark in all) ' [$mark]'].join()}'
            '${saysMessage ? ': ${violation.message}' : ''}',
        if (saysFix) '    fix: ${violation.howToFix}',
      ],
      saying: [if (saysMessage) message, if (saysFix) fix],
    );
  }
}
