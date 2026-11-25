import 'dart:convert';

import 'package:assay_agent/src/message/message_sections.dart';
import 'package:assay_agent/src/message/message_selection.dart';
import 'package:assay_agent/src/message/message_texts.dart';
import 'package:assay_agent/src/result/gate_result.dart';

/// What the message of the gate says of what the change under judgement
/// added besides violations: the new suppressions, the new coverage-ignore
/// comments and the configuration changes, and what of it blocks.
///
/// A new suppression and a new coverage-ignore comment in the change under
/// judgement at turn end, the change of an agent session, block the turn
/// end, whatever the verdict of the gate: a suppression justified or not,
/// whatever the options of the project say of justifications, and a
/// coverage-ignore comment whether or not the gate judges coverage, which
/// it never does at turn end. An agent that is told what fails is not to
/// hide it, from the rules or from a coverage condition. A configuration
/// change blocks nothing.
final class ChangeSections {
  /// Creates what the message says of the change of the result that
  /// [selected] says.
  ChangeSections(MessageSelection selected) : _selected = selected;

  final MessageSelection _selected;

  GateResult get _result => _selected.result;

  /// Whether the new suppressions block the turn end.
  bool get _suppressionsBlock =>
      _selected.atTurnEnd && _result.newSuppressions.isNotEmpty;

  /// Whether the new coverage-ignore comments block the turn end.
  bool get _coverageIgnoresBlock =>
      _selected.atTurnEnd && _result.newCoverageIgnores.isNotEmpty;

  /// Whether what the change added holds the agent.
  bool get blocks => _suppressionsBlock || _coverageIgnoresBlock;

  /// What the head line says after the verdict of what the change added
  /// that blocks, each with its count, such as
  /// ` - blocked: new suppressions (1)`; empty where nothing of it blocks.
  String get blockedBy {
    final what = [
      if (_suppressionsBlock)
        'new suppressions (${_result.newSuppressions.length})',
      if (_coverageIgnoresBlock)
        'new coverage-ignore comments (${_result.newCoverageIgnores.length})',
    ];
    return what.isEmpty ? '' : ' - blocked: ${what.join(', ')}';
  }

  /// How many of each the change added, for the head line: each kind
  /// where it added one.
  List<String> get counts => [
    if (_result.newSuppressions.isNotEmpty)
      countOf(_result.newSuppressions.length, 'new suppression'),
    if (_result.newCoverageIgnores.isNotEmpty)
      countOf(_result.newCoverageIgnores.length, 'new coverage-ignore comment'),
    if (_result.configurationChanges.isNotEmpty)
      countOf(_result.configurationChanges.length, 'configuration change'),
  ];

  /// What is to be done about what blocks, in the order it is done in.
  List<String> get steps => [
    if (_suppressionsBlock)
      'fix what each new suppression hides and delete the suppression',
    if (_coverageIgnoresBlock)
      'cover what each new coverage-ignore comment hides and delete the '
          'comment',
  ];

  /// The parts of the message of what the change added, in their fixed
  /// order.
  List<MessageSection> sections() => [
    _newSuppressions(),
    _newCoverageIgnores(),
    _configurationChanges(),
  ];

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

  MessageSection _newCoverageIgnores() => MessageSection(
    'New coverage-ignore comments',
    note: _coverageIgnoresBlock ? coverageIgnoresBlockNote : null,
    deliverable: true,
    items: [
      for (final added in _selected.sortedCoverageIgnores())
        MessageItem.of(
          ['  ${coverageIgnoreText(added)}'],
          group: added.file,
          key: 'coverage_ignore:${added.identity}',
        ),
    ],
  );

  MessageSection _configurationChanges() => MessageSection(
    'Configuration changes',
    deliverable: true,
    items: [
      for (final change in _result.configurationChanges)
        MessageItem.of(
          ['  ${configurationChangeText(change)}'],
          key:
              'configuration:${change.key}:${jsonEncode(change.before)}:'
              '${jsonEncode(change.after)}',
        ),
    ],
  );
}
