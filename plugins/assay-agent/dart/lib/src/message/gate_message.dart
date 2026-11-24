import 'dart:convert';

import 'package:assay_agent/src/message/delivered_record.dart';
import 'package:assay_agent/src/message/message_sections.dart';
import 'package:assay_agent/src/message/message_selection.dart';
import 'package:assay_agent/src/message/message_texts.dart';
import 'package:assay_agent/src/result/gate_result.dart';
import 'package:assay_agent/src/result/result_items.dart';
import 'package:assay_agent/src/result/result_kinds.dart';

/// What the gate tells an agent: the ordered text within the budget, and
/// whether there is anything to hand over.
final class GateMessage {
  /// Creates a message.
  const GateMessage({
    required this.text,
    required this.deliver,
    required this.counts,
    this.blocks = false,
  });

  /// The most characters a message has: about 8,000. The hook protocol of
  /// an agent caps the text a hook hands to the model, and cuts what is over
  /// its cap down to a short preview.
  static const budget = 8000;

  /// The text for the agent: plain text without escape codes.
  final String text;

  /// Whether [text] is to be handed to the agent. It is `false` when the
  /// gate passes and nothing is new since the earlier gate runs of the
  /// session: the agent then stops.
  final bool deliver;

  /// The counts of the first line of [text] by themselves, without the
  /// verdict and the scope before them: what was judged and what was
  /// found, such as `1 blocking, 0 advisory, 1 changed file`. A notice for
  /// the person names them.
  final String counts;

  /// Whether the message is one that holds the agent: the gate fails, or
  /// the change of the session holds a new suppression; see
  /// [composeGateMessage].
  final bool blocks;
}

/// Composes the message of the gate for an agent from [result], what a
/// run of `assay gate` found, and returns
/// it with the session's record of what was delivered, brought up to date.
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
/// A new suppression in the change under judgement at turn end blocks the
/// turn end, whether or not it has a justification and whatever the
/// options of the project say of justifications, and the message says so:
/// its head line, after the verdict, says that the new suppressions block,
/// what to do next is to fix what each hides and delete it, and the part of
/// the new suppressions says so too, and that a suppression the person
/// asked for is told to the person and left. The verdict of the gate stays
/// what the gate said: a continuous integration run is not held by it.
///
/// A message that blocks says everything, whether or not it was delivered
/// before. A gate that passes says only what [delivered] does not hold: the
/// advisory violations, new suppressions, configuration changes and
/// whole-project results that are new in the session. When there is none,
/// the message is not to be handed over.
///
/// What the message covered is recorded as delivered, also what it covered
/// only by a count of what was left out: the count and the path of the full
/// report were handed over.
({GateMessage message, DeliveredRecord delivered}) composeGateMessage(
  GateResult result,
  DeliveredRecord delivered,
) => _Composer(result, delivered).compose();

final class _Composer {
  _Composer(this.parts, this.delivered) : _selected = MessageSelection(parts);

  final GateResult parts;
  final DeliveredRecord delivered;
  final MessageSelection _selected;

  /// The messages and the how-to-fix texts already said, each with its
  /// rule.
  final Set<(String, String, String)> _said = {};

  bool get _atTurnEnd => _selected.atTurnEnd;

  bool get _passes => parts.failedBecause.isEmpty;

  /// Whether the new suppressions block: they do in the change under
  /// judgement at turn end, the change of an agent session.
  bool get _suppressionsBlock => _atTurnEnd && parts.newSuppressions.isNotEmpty;

  /// Whether the message holds the agent.
  bool get _blocks => !_passes || _suppressionsBlock;

  ({GateMessage message, DeliveredRecord delivered}) compose() {
    final sections = [
      for (final section in _sections())
        if (_blocks) section else section.onlyNew(delivered),
    ].where((section) => section.items.isNotEmpty).toList();
    final counts = _counts();
    final head = [
      _headLine(counts),
      _next(anythingNew: sections.isNotEmpty),
    ].join('\n');
    final foot = [
      if (!_atTurnEnd) projectJudgementClosing,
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
        deliver: _blocks || sections.isNotEmpty,
        counts: counts,
        blocks: _blocks,
      ),
      delivered: delivered.adding([
        for (final section in sections)
          for (final item in section.items) ?item.key,
      ]),
    );
  }

  /// The length of what stands between two parts of the text.
  static const _blankLine = 2;

  /// The first line: the verdict, that the new suppressions block where
  /// they do, the scope and [counts].
  String _headLine(String counts) {
    final verdict = _passes ? 'PASS' : 'FAIL';
    final blocked = _suppressionsBlock
        ? ' - blocked: new suppressions (${parts.newSuppressions.length})'
        : '';
    final scope = _atTurnEnd ? 'changed files' : 'project';
    return 'assay gate: $verdict$blocked - scope: $scope - $counts';
  }

  /// What was judged and what was found, each as a count, in one line.
  String _counts() {
    final errors = parts.configurationErrors.length;
    final notJudged = parts.files.where(_selected.failsWhenNotCompiling).length;
    final counts = errors > 0
        ? [_count(errors, 'configuration error'), 'nothing is judged reliably']
        : [
            '${_selected.blocking.length} blocking',
            '${_selected.advisory.length} advisory',
            if (notJudged > 0) '${_count(notJudged, 'file')} not judged',
            if (!_atTurnEnd && _inBaseline > 0) '$_inBaseline in the baseline',
            if (_atTurnEnd && parts.baselineGrowth.isNotEmpty)
              '${_count(parts.baselineGrowth.length, 'baseline entry', 'baseline entries')} '
                  'added',
            if (parts.newSuppressions.isNotEmpty)
              _count(parts.newSuppressions.length, 'new suppression'),
            if (parts.configurationChanges.isNotEmpty)
              _count(parts.configurationChanges.length, 'configuration change'),
            if (_selected.wholeProjectCount > 0)
              _count(_selected.wholeProjectCount, 'whole-project result'),
            _filesCount,
          ];
    return counts.join(', ');
  }

  /// How many violations of the result the baseline knows.
  int get _inBaseline =>
      parts.violations.where((violation) => violation.inBaseline).length;

  /// How many files the result holds: the changed files at turn end, every
  /// file in the project judgement.
  String get _filesCount => _atTurnEnd
      ? _count(parts.files.where((file) => file.changed).length, 'changed file')
      : _count(parts.files.length, 'file');

  /// The one statement of what to do next.
  String _next({required bool anythingNew}) {
    if (!_blocks) {
      return anythingNew
          ? 'Next: nothing is required. What follows is new in this session '
                'and does not fail the gate.'
          : 'Nothing new to hand over.';
    }
    final steps = _steps();
    final what = steps.length == 1
        ? steps.single
        : '${steps.take(steps.length - 1).join(', ')}, and ${steps.last}';
    return _atTurnEnd
        ? 'Next: $what. The gate judges again when the turn ends.'
        : 'Next: $what, then run `assay gate` again.';
  }

  /// What is to be done about each way in which the gate fails, in the
  /// order it is done in.
  List<String> _steps() {
    final reasons = parts.failedBecause;
    final toFix = [
      if (reasons.contains(FailureReason.compileError)) 'the compile errors',
      if (reasons.contains(FailureReason.blockingViolation))
        'the blocking violations',
    ];
    return [
      // Nothing in a file of the project is wrong when the packages were not
      // fetched, and neither `flutter clean` nor a fresh checkout leaves a
      // trace that the configuration errors would name.
      if (reasons.contains(FailureReason.configurationError) &&
          parts.packagesNotFetched)
        'fetch the packages of the project with `flutter pub get` or '
            '`dart pub get` (the package `$_presetPackage`, which '
            'holds the presets, cannot be resolved)'
      else if (reasons.contains(FailureReason.configurationError))
        'correct the configuration errors',
      if (toFix.isNotEmpty) 'fix ${toFix.join(' and ')}',
      if (reasons.contains(FailureReason.baselineGrowth))
        'remove the entries added to the baseline',
      if (_suppressionsBlock)
        'fix what each new suppression hides and delete the suppression',
    ];
  }

  /// The parts between the head and the foot, in their fixed order.
  List<MessageSection> _sections() => [
    _configurationErrors(),
    _compileErrors(),
    _blockingViolations(),
    if (_atTurnEnd) _baselineGrowth(),
    _newSuppressions(),
    _configurationChanges(),
    _advisoryViolations(),
    _wholeProject(),
  ];

  MessageSection _configurationErrors() => MessageSection(
    'Configuration errors',
    items: [
      for (final error in parts.configurationErrors)
        MessageItem.of([
          [error.file, ?error.key].join(': '),
          '  ${error.message}',
        ]),
    ],
  );

  MessageSection _compileErrors() {
    final notJudged = parts.files.where(_selected.failsWhenNotCompiling).length;
    return MessageSection(
      'Compile errors',
      note:
          '${_count(notJudged, 'file')} not judged; rules are applied to a '
          'file once it compiles',
      items: [
        for (final error in MessageSelection.sortedErrors(
          _selected.failingCompileErrors,
        ))
          MessageItem.of([_compileErrorLine(error)], group: error.file),
      ],
    );
  }

  MessageSection _blockingViolations() => MessageSection(
    'Blocking violations',
    items: [
      for (final violation in MessageSelection.sortedViolations(
        _selected.blocking,
      ))
        ViolationItem(
          violation,
          marks: [
            if (_atTurnEnd && violation.inBaseline) inBaselineOfChangedFile,
          ],
        ),
    ],
  );

  MessageSection _baselineGrowth() => MessageSection(
    'Baseline growth',
    note:
        'only a person adds entries to the baseline; remove them from '
        'the baseline file and fix the violations',
    items: _growthItems(),
  );

  MessageSection _newSuppressions() => MessageSection(
    'New suppressions',
    note: _suppressionsBlock ? suppressionsBlockNote : null,
    deliverable: true,
    items: [
      for (final added in _selected.sortedSuppressions())
        MessageItem.of(
          ['  ${suppressionText(added)}'],
          group: added.file,
          key: 'suppression:${added.identity}',
        ),
    ],
  );

  MessageSection _configurationChanges() => MessageSection(
    'Configuration changes',
    deliverable: true,
    items: [
      for (final change in parts.configurationChanges)
        MessageItem.of(
          ['  ${configurationChangeText(change)}'],
          key:
              'configuration:${change.key}:${jsonEncode(change.before)}:'
              '${jsonEncode(change.after)}',
        ),
    ],
  );

  MessageSection _advisoryViolations() => MessageSection(
    _atTurnEnd ? 'Advisory violations in changed files' : 'Advisory violations',
    note: 'they do not fail the gate',
    deliverable: true,
    items: [
      for (final violation in MessageSelection.sortedViolations(
        _selected.advisory,
      ))
        ViolationItem(violation, key: violation.fingerprint),
    ],
  );

  MessageSection _wholeProject() => MessageSection(
    'Whole project',
    note: _atTurnEnd
        ? 'also in files the change did not touch; they do not fail the '
              'gate'
        : 'results of the cross-file checks; they do not fail the gate',
    deliverable: true,
    items: [
      for (final violation in MessageSelection.sortedViolations(
        _selected.crossFile,
      ))
        ViolationItem(violation, key: violation.fingerprint),
      for (final error in MessageSelection.sortedErrors(
        _selected.reportedCompileErrors,
      ))
        MessageItem.of(
          [_compileErrorLine(error)],
          group: '${error.file} (does not compile)',
          key: 'compile_error:${error.file}:${error.code}:${error.message}',
        ),
    ],
  );

  /// The entries added to the baseline, each under its growth record.
  List<MessageItem> _growthItems() => [
    for (final (:record, :entries) in growthByRecord(
      parts.baselineGrowth,
      parts.growthRecords,
    ))
      for (final entry in entries)
        MessageItem.of(['  ${growthEntryText(entry)}'], group: record),
  ];

  static String _compileErrorLine(CompileError error) =>
      '  ${error.range.startLine}:${error.range.startColumn} ${error.code}: '
      '${error.message}';
}

/// The package that holds the presets, which cannot be resolved where the
/// packages of the project are not fetched.
const _presetPackage = 'assay_lints';

/// [count] of what [one] names, as `1 file` or `3 files`; [many] is the
/// plural where it is not [one] with an s.
String _count(int count, String one, [String? many]) =>
    count == 1 ? '1 $one' : '$count ${many ?? '${one}s'}';
