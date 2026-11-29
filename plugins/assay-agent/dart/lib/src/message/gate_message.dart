import 'package:assay_agent/src/message/change_sections.dart';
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
  /// the change of the session holds a new suppression or a new
  /// coverage-ignore comment; see [composeGateMessage].
  final bool blocks;
}

/// Composes the message of the gate for an agent from [result], what a
/// run of `assay gate` found, and returns
/// it with the session's record of what was delivered, brought up to date.
///
/// The message is plain text in a fixed order: a head line with the verdict,
/// the scope and the counts, and below it what to do next; the compile
/// errors of the files that are not judged; the blocking violations by
/// file; baseline growth; the new suppressions, the new coverage-ignore
/// comments and the configuration changes; the advisory violations; the
/// whole-project results; and a foot line with the path of the full report.
/// Where the gate fails on the advisory violations, as the project's
/// `assay.gate.fail_on_advisory` asks, they come right after the blocking
/// ones, and their part says that they fail the gate.
/// A part with nothing in it is left out. The message and the how-to-fix
/// text of a rule are said once, with the first violation of the rule, and
/// again only where they differ.
///
/// The text is never longer than [GateMessage.budget]. The head and the
/// foot are always there. The parts between them take the budget in their
/// order: a part that does not fit is cut to a count of what was left out,
/// and every part keeps at least its heading, which holds its count.
///
/// A new suppression in the change under judgement at turn end blocks the
/// turn end, whether or not it has a justification and whatever the
/// options of the project say of justifications, and so does a new
/// coverage-ignore comment (see [ChangeSections]). The message says so:
/// its head line, after the verdict, says which of them block and how
/// many, what to do next is to fix what each suppression hides, or to
/// cover what each comment hides with a test, and to delete it, and the
/// part of each says so too, and that one the person asked for is told to
/// the person and left. The verdict of the gate stays what the gate said:
/// a continuous integration run is not held by them.
///
/// A message that blocks says everything, whether or not it was delivered
/// before. A gate that passes says only what [delivered] does not hold: the
/// advisory violations, new suppressions, new coverage-ignore comments,
/// configuration changes and whole-project results that are new in the
/// session. When there is none, the message is not to be handed over.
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

  /// What the message says of what the change added besides violations.
  late final _change = ChangeSections(_selected);

  /// The messages and the how-to-fix texts already said, each with its
  /// rule.
  final Set<(String, String, String)> _said = {};

  bool get _atTurnEnd => _selected.atTurnEnd;

  bool get _passes => parts.failedBecause.isEmpty;

  /// Whether the gate fails on the advisory violations, as the project's
  /// `assay.gate.fail_on_advisory` asks.
  bool get _advisoryFails =>
      parts.failedBecause.contains(FailureReason.advisoryViolation);

  /// Whether the message holds the agent.
  bool get _blocks => !_passes || _change.blocks;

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

  /// The first line: the verdict, what the change added that blocks where
  /// something does, the scope and [counts].
  String _headLine(String counts) {
    final verdict = _passes ? 'PASS' : 'FAIL';
    final scope = _atTurnEnd ? 'changed files' : 'project';
    return 'assay gate: $verdict${_change.blockedBy} - scope: $scope - '
        '$counts';
  }

  /// What was judged and what was found, each as a count, in one line.
  String _counts() {
    final errors = parts.configurationErrors.length;
    final notJudged = parts.files.where(_selected.failsWhenNotCompiling).length;
    final counts = errors > 0
        ? [countOf(errors, 'configuration error'), 'nothing is judged reliably']
        : [
            '${_selected.blocking.length} blocking',
            '${_selected.advisory.length} advisory',
            if (notJudged > 0) '${countOf(notJudged, 'file')} not judged',
            if (!_atTurnEnd && _inBaseline > 0) '$_inBaseline in the baseline',
            if (_atTurnEnd && parts.baselineGrowth.isNotEmpty)
              '${countOf(parts.baselineGrowth.length, 'baseline entry', 'baseline entries')} '
                  'added',
            ..._change.counts,
            if (_selected.wholeProjectCount > 0)
              countOf(_selected.wholeProjectCount, 'whole-project result'),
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
      ? countOf(
          parts.files.where((file) => file.changed).length,
          'changed file',
        )
      : countOf(parts.files.length, 'file');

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
    final toFix = _toFix(reasons);
    return [
      ?_configurationStep(reasons),
      if (toFix.isNotEmpty) 'fix ${toFix.join(' and ')}',
      if (reasons.contains(FailureReason.baselineGrowth))
        'remove the entries added to the baseline',
      if (reasons.contains(FailureReason.gateCondition))
        'meet the gate conditions',
      ..._change.steps,
    ];
  }

  /// What is to be fixed in the code where the gate fails for [reasons]:
  /// the compile errors, then the violations that fail it.
  List<String> _toFix(Iterable<FailureReason> reasons) => [
    if (reasons.contains(FailureReason.compileError)) 'the compile errors',
    ?switch ((
      reasons.contains(FailureReason.blockingViolation),
      _advisoryFails,
    )) {
      (true, true) => 'the blocking and the advisory violations',
      (true, false) => 'the blocking violations',
      (false, true) => 'the advisory violations',
      (false, false) => null,
    },
  ];

  /// What is to be done about the configuration errors among [reasons], or
  /// `null` where there are none.
  ///
  /// Nothing in a file of the project is wrong when the packages were not
  /// fetched, and neither `flutter clean` nor a fresh checkout leaves a
  /// trace that the configuration errors would name.
  String? _configurationStep(Iterable<FailureReason> reasons) {
    if (!reasons.contains(FailureReason.configurationError)) return null;
    return parts.packagesNotFetched
        ? 'fetch the packages of the project with `flutter pub get` or '
              '`dart pub get` (the package `$_presetPackage`, which '
              'holds the presets, cannot be resolved)'
        : 'correct the configuration errors';
  }

  /// The parts between the head and the foot, in their fixed order.
  List<MessageSection> _sections() => [
    _configurationErrors(),
    _compileErrors(),
    _blockingViolations(),
    if (_advisoryFails) _advisoryViolations(),
    if (_atTurnEnd) _baselineGrowth(),
    ..._change.sections(),
    if (!_advisoryFails) _advisoryViolations(),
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
          '${countOf(notJudged, 'file')} not judged; rules are applied to a '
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

  MessageSection _advisoryViolations() => MessageSection(
    _atTurnEnd ? 'Advisory violations in changed files' : 'Advisory violations',
    note: _advisoryFails
        ? 'they fail the gate, as the project sets '
              '`assay.gate.fail_on_advisory`'
        : 'they do not fail the gate',
    deliverable: true,
    items: [
      for (final violation in MessageSelection.sortedViolations(
        _selected.advisory,
      ))
        ViolationItem(
          violation,
          key: violation.fingerprint,
          marks: [
            if (_advisoryFails && _atTurnEnd && violation.inBaseline)
              inBaselineOfChangedFile,
          ],
        ),
    ],
  );

  MessageSection _wholeProject() => MessageSection(
    'Whole project',
    note: _atTurnEnd
        ? 'in a file the change touched or in another; they do not fail '
              'the gate'
        : 'results of the cross-file and project-file checks; they do not '
              'fail the gate',
    deliverable: true,
    items: [
      for (final violation in MessageSelection.sortedViolations(
        _selected.wholeProject,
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
