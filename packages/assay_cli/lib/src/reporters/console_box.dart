import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';

/// What a box holds: rows, set in the width they are given.
abstract interface class BoxPart {
  /// The rows of the part in [style], none wider than [width] columns as
  /// [ConsoleStyle.columnsOf] counts them.
  List<String> linesIn(ConsoleStyle style, int width);
}

/// Text that runs over the rows of a box, broken between words.
final class BoxText implements BoxPart {
  /// Creates the text [spans], [indent] columns in from the left of the
  /// box, its later lines [hanging] columns further in. With [toTheRight]
  /// each line stands at the right of the box.
  const BoxText(
    this.spans, {
    this.indent = 0,
    this.hanging = 0,
    this.toTheRight = false,
  });

  /// The text [text] in one paint, [paint] where it is given.
  BoxText.of(String text, {Paint? paint, int indent = 0, int hanging = 0})
    : this(
        [Span(text, paint: paint)],
        indent: indent,
        hanging: hanging,
      );

  /// The pieces of the text.
  final List<Span> spans;

  /// The columns before every line.
  final int indent;

  /// The columns before every line after the first, beyond [indent].
  final int hanging;

  /// Whether each line stands at the right of the box.
  final bool toTheRight;

  @override
  List<String> linesIn(ConsoleStyle style, int width) => [
    for (final line in setIn(spans, width - indent, hanging: hanging))
      if (toTheRight)
        padded(line, width, toTheRight: true)
      else
        '${' ' * indent}$line',
  ];
}

/// An empty row, which stands between two groups of rows.
final class BoxGap implements BoxPart {
  /// Creates the row.
  const BoxGap();

  @override
  List<String> linesIn(ConsoleStyle style, int width) => const [''];
}

/// The colour of the frame and the title of a box, in the form for a
/// terminal: what the box says of the judgement.
enum BoxTone {
  /// A box like most: its frame is secondary text and its title bold.
  plain,

  /// The box of what is in order, such as a verdict that passes: green.
  inOrder,

  /// The box of what fails, such as a verdict that fails or the
  /// configuration errors: red.
  failing,

  /// The box of what is reported and makes nothing fail, such as a
  /// baseline whose entries no longer all match: yellow.
  notice,
}

/// A titled box of rows, as wide as the page it is drawn on.
///
/// ```text
/// ╭─ Title ───────────────── right ─╮
/// │ row                             │
/// ╰─────────────────────────────────╯
/// ```
///
/// The plain form draws it with `+`, `-` and `|`. A row has one column of
/// space inside each side. A title and a text on the right that do not fit
/// in the top line move into the rows, where they are set like any text,
/// so that no line of a box is wider than the box. A box with no rows has
/// its title as its one row, so that it is never an empty frame:
///
/// ```text
/// ╭─────────────────────────────────╮
/// │ ✓ 1 file changed.               │
/// ╰─────────────────────────────────╯
/// ```
final class ConsoleBox {
  /// Creates the box titled [title] with the rows of [parts], and [right]
  /// at the right of its top line where it is given.
  const ConsoleBox(
    this.title,
    this.parts, {
    this.right,
    this.tone = BoxTone.plain,
  });

  /// The title, which may come from what a project holds.
  final String title;

  /// The text at the right of the top line, such as a count, or `null`.
  final String? right;

  /// What the box holds, from the top.
  final List<BoxPart> parts;

  /// The colour of the frame and of the title.
  final BoxTone tone;

  /// The lines of the box in [style], each [width] columns wide.
  List<String> linesIn(ConsoleStyle style, int width) {
    final inner = width - 2 * _side;
    final frame = _Frame(style, tone);
    final (top, moved) = _topLine(frame, width);
    final side = frame.paint(frame.vertical);
    return [
      top,
      for (final part in [...moved, ...parts])
        for (final line in part.linesIn(style, inner))
          '$side ${padded(line, inner)} $side',
      frame.paint(
        '${frame.bottomLeft}${frame.horizontal * (width - 2)}'
        '${frame.bottomRight}',
      ),
    ];
  }

  /// The columns a row of a box takes beside its text, on each side: the
  /// frame and a space.
  static const _side = 2;

  /// The columns of the top line that the frame and the spaces take beside
  /// the title, and beside the text on the right.
  static const _besideTheTitle = 5;
  static const _besideTheRight = 3;

  /// The top line of the box, and the parts that the title or the text on
  /// the right move into the rows where they do not fit in it, or where the
  /// box has no rows of its own.
  (String, List<BoxPart>) _topLine(_Frame frame, int width) {
    final title = ConsoleStyle.shown(this.title);
    final right = switch (this.right) {
      final right? => ConsoleStyle.shown(right),
      null => null,
    };
    // What the top line holds beside the fill: `╭─ `, the title, a space
    // and `╮`, and ` `, the text on the right and ` ─` where it has one.
    final fill = width - ConsoleStyle.columnsOf(title) - _besideTheTitle;
    final rightColumns = right == null
        ? 0
        : ConsoleStyle.columnsOf(right) + _besideTheRight;
    final h = frame.horizontal;
    final start = '${frame.paint('${frame.topLeft}$h')} ${frame.title(title)} ';
    if (parts.isNotEmpty && right != null && fill - rightColumns >= 1) {
      return (
        '$start${frame.paint(h * (fill - rightColumns))} $right '
            '${frame.paint('$h${frame.topRight}')}',
        const <BoxPart>[],
      );
    }
    final rightRow = [
      if (right != null) BoxText([Span(right)], toTheRight: true),
    ];
    if (parts.isNotEmpty && fill >= 1) {
      return ('$start${frame.paint('${h * fill}${frame.topRight}')}', rightRow);
    }
    return (
      frame.paint('${frame.topLeft}${h * (width - 2)}${frame.topRight}'),
      [
        BoxText([Span(title, paint: frame.title)]),
        ...rightRow,
      ],
    );
  }
}

/// The characters and the colours a box is framed with.
final class _Frame {
  _Frame(this.style, this.tone);

  final ConsoleStyle style;
  final BoxTone tone;

  String get horizontal => style.unicode ? '─' : '-';
  String get vertical => style.unicode ? '│' : '|';
  String get topLeft => style.unicode ? '╭' : '+';
  String get topRight => style.unicode ? '╮' : '+';
  String get bottomLeft => style.unicode ? '╰' : '+';
  String get bottomRight => style.unicode ? '╯' : '+';

  /// [text], a part of the frame, in its colour.
  String paint(String text) => switch (tone) {
    BoxTone.plain => style.dim(text),
    BoxTone.inOrder => style.green(text),
    BoxTone.failing => style.red(text),
    BoxTone.notice => style.yellow(text),
  };

  /// [text], the title, in its colour.
  String title(String text) => switch (tone) {
    BoxTone.plain => style.bold(text),
    BoxTone.inOrder => style.bold(style.green(text)),
    BoxTone.failing => style.bold(style.red(text)),
    BoxTone.notice => style.bold(style.yellow(text)),
  };
}
