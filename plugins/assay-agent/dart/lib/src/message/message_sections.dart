import 'package:assay_agent/src/message/delivered_record.dart';
import 'package:assay_agent/src/message/message_texts.dart';
import 'package:assay_agent/src/printable.dart';
import 'package:assay_agent/src/result/result_items.dart';
import 'package:assay_agent/src/result/result_kinds.dart';

/// A text said of a rule in the message: its kind, `message` or `fix`,
/// the rule it is said of, and the text itself.
typedef SaidOfRule = ({String kind, String rule, String text});

/// One part of the message between the head and the foot: a heading with
/// the count of its items, and the items.
final class MessageSection {
  /// Creates the part with the heading [title] and the given items.
  MessageSection(
    this.title, {
    required this.items,
    this.note,
    this.deliverable = false,
    this.onlyNewItems = false,
  });

  /// What the heading starts with.
  final String title;

  /// What the heading says after the count.
  final String? note;

  /// Whether a gate that passes hands the items over, each once in a
  /// session.
  final bool deliverable;

  /// Whether [items] are only those not delivered before.
  final bool onlyNewItems;

  /// The items of the part, in their order.
  final List<MessageItem> items;

  /// This part as a gate that passes says it: with the items that
  /// [delivered] does not hold, and with none when the part is one that
  /// only a failing gate says.
  MessageSection onlyNew(DeliveredRecord delivered) => MessageSection(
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
  String within(int budget, Set<SaidOfRule> said) {
    final lines = [_heading];
    var used = _heading.length;
    String? group;
    var fitted = 0;
    for (final item in items) {
      final (lines: itemLines, :saying) = item.render(said);
      final heading = item.group == group ? null : item.group;
      // Each is one line, whatever the file or the message it names holds.
      final added = [?heading, ...itemLines].map(printable).toList();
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
abstract base class MessageItem {
  /// Creates an item that stands under [group] and is recorded by [key].
  const MessageItem({this.group, this.key});

  /// An item of the fixed [lines].
  factory MessageItem.of(List<String> lines, {String? group, String? key}) =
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
  ({List<String> lines, List<SaidOfRule> saying}) render(Set<SaidOfRule> said);
}

final class _FixedItem extends MessageItem {
  const _FixedItem(this.lines, {super.group, super.key});

  final List<String> lines;

  @override
  ({List<String> lines, List<SaidOfRule> saying}) render(
    Set<SaidOfRule> said,
  ) => (lines: lines, saying: const []);
}

/// A violation: its place and its rule, with the message and the how-to-fix
/// text of the rule unless they were said before.
final class ViolationItem extends MessageItem {
  /// Creates the item of [violation], which stands under its file.
  ViolationItem(this.violation, {this.marks = const [], super.key})
    : super(group: violation.file);

  /// The violation the item says.
  final ResultViolation violation;

  /// What is said of this violation in particular, in its line.
  final List<String> marks;

  @override
  ({List<String> lines, List<SaidOfRule> saying}) render(Set<SaidOfRule> said) {
    final message = (
      kind: 'message',
      rule: violation.rule,
      text: violation.message,
    );
    final fix = (kind: 'fix', rule: violation.rule, text: violation.howToFix);
    final saysMessage = !said.contains(message);
    final saysFix = violation.howToFix.isNotEmpty && !said.contains(fix);
    final all = [
      if (violation.source == ViolationSource.sdk) 'sdk',
      if (violation.fixAvailable) fixAvailable,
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
