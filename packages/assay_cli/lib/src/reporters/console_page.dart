import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';

/// What a text for a person to read is drawn on: the form of its marks
/// and its colour, and its width, which every box of the text has.
///
/// The width is that of the terminal where standard output is one, kept
/// between [narrowest] and [widest], and [notTerminalWidth] where it is
/// not, as for a pipe, a CI log or a file.
final class ConsolePage {
  /// Creates the page drawn in [style], [width] columns wide.
  const ConsolePage(this.style, {this.width = notTerminalWidth});

  /// Creates the page of standard output drawn in [style]: as wide as
  /// [terminalColumns], the columns of the terminal that standard output
  /// is, or `null` where it is none, make it, see [widthFor].
  ConsolePage.of(this.style, {required int? terminalColumns})
    : width = widthFor(terminalColumns);

  /// The width where standard output is not a terminal, and of a report
  /// written to a file.
  static const notTerminalWidth = 100;

  /// The narrowest a page is made on a terminal, however narrow.
  static const narrowest = 60;

  /// The widest a page is made on a terminal, however wide.
  static const widest = 120;

  /// The width of a page on a terminal of [terminalColumns] columns, or
  /// where standard output is no terminal, for `null`.
  static int widthFor(int? terminalColumns) => switch (terminalColumns) {
    null => notTerminalWidth,
    final columns => columns.clamp(narrowest, widest),
  };

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The columns of the page: the width of each of its boxes.
  final int width;

  /// The columns a row inside a box has for its text: the width of the
  /// page but the frame and the space inside it on each side.
  int get innerWidth => width - _frameAndPadding;

  static const _frameAndPadding = 4;

  /// [box], drawn as wide as the page.
  String box(ConsoleBox box) => box.linesIn(style, width).join('\n');

  /// [boxes] with one empty line between each two, and below them [below],
  /// lines that stand under the last box, such as how long a run took.
  /// The text ends with a line feed.
  String drawn(List<ConsoleBox> boxes, {List<String> below = const []}) =>
      '${[boxes.map(box).join('\n\n'), ...below].join('\n')}\n';

  /// The lines of [spans], set as wide as the page, outside a box.
  List<String> lines(List<Span> spans, {int hanging = 0}) =>
      setIn(spans, width, hanging: hanging);
}
