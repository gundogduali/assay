import 'package:assay_cli/src/printable.dart';

/// The form of the text the program writes for a person to read: the marks
/// it is drawn with, and whether it carries colour.
///
/// There is one layout, drawn in three forms. A terminal gets Unicode marks
/// and colour. A terminal whose user asked for no colour gets the Unicode
/// marks alone. Everything that is not a terminal, such as a pipe, a file, a
/// CI log or the hook of a coding agent, gets ASCII characters only and no
/// escape code.
///
/// The only escape codes of a text are the ones the style draws its
/// colours with, see [ownCodes]. What a project holds is shown through
/// [shown]: the name of a file, a rule, a key or a message never brings an
/// escape code or a line of its own into the text.
enum ConsoleStyle {
  /// For a terminal: Unicode marks and colour.
  terminal(unicode: true, colour: true),

  /// For a terminal whose user asked for no colour: Unicode marks only.
  terminalWithoutColour(unicode: true, colour: false),

  /// For what is not a terminal: ASCII characters only, and no escape code.
  plain(unicode: false, colour: false);

  const ConsoleStyle({required this.unicode, required this.colour});

  /// The style for standard output.
  ///
  /// [choice] is what the person asked for. With [ColourChoice.auto] the
  /// style follows where the text goes: [outIsTerminal] says whether
  /// standard output is a terminal that shows colour, and [noColour] whether
  /// the person asked every program for no colour, through the environment
  /// variable `NO_COLOR`. The two other choices force a form whatever
  /// standard output is.
  factory ConsoleStyle.of(
    ColourChoice choice, {
    required bool outIsTerminal,
    required bool noColour,
  }) => switch (choice) {
    ColourChoice.always => terminal,
    ColourChoice.never => plain,
    ColourChoice.auto when !outIsTerminal => plain,
    ColourChoice.auto when noColour => terminalWithoutColour,
    ColourChoice.auto => terminal,
  };

  /// Whether the marks may be characters outside ASCII.
  final bool unicode;

  /// Whether the text carries colour.
  final bool colour;

  /// The widest a line of running text is made. A word that is longer, such
  /// as a path, is never broken: it makes its line longer.
  static const width = 80;

  /// The escape codes the styles draw with, and no other: bold, secondary
  /// text, the three colours, and the code that ends each of them.
  static final RegExp ownCodes = RegExp(
    '\x1B\\[(?:${[_reset, _bold, _dim, _red, _green, _yellow].join('|')})m',
  );

  static const _reset = '0';
  static const _bold = '1';
  static const _dim = '2';
  static const _red = '31';
  static const _green = '32';
  static const _yellow = '33';

  /// [text], which comes from what a project holds, as one line of it is
  /// shown: every character a terminal would act on in a form that is
  /// seen, a line feed among them.
  static String shown(String text) => printable(text);

  /// The mark of what makes a judgement fail.
  String get failMark => unicode ? '✗' : 'x';

  /// The mark of what is in order.
  String get passMark => unicode ? '✓' : 'ok';

  /// The mark of what is reported and makes nothing fail.
  String get noticeMark => '!';

  /// The mark that leads to what to do.
  String get arrow => unicode ? '→' : '->';

  /// What stands between the parts of one line.
  String get separator => unicode ? ' · ' : ' * ';

  /// The sign before a count of occurrences.
  String get times => unicode ? '×' : 'x';

  /// The mark of a rule that is on.
  String get onMark => unicode ? '●' : '+';

  /// The mark of a rule that is not on.
  String get offMark => unicode ? '○' : '-';

  /// The sign between two versions that differ.
  String get differs => unicode ? '≠' : '!=';

  /// [text] in bold.
  String bold(String text) => _paint(text, _bold);

  /// [text] as secondary text.
  String dim(String text) => _paint(text, _dim);

  /// [text] in the colour of what makes a judgement fail.
  String red(String text) => _paint(text, _red);

  /// [text] in the colour of what is in order.
  String green(String text) => _paint(text, _green);

  /// [text] in the colour of what is reported and makes nothing fail.
  String yellow(String text) => _paint(text, _yellow);

  /// [parts] on one line, with the [separator] between them.
  String joined(Iterable<String> parts) => parts.join(separator);

  /// A count chip: [text] in square brackets, as secondary text.
  String chip(String text) => dim('[$text]');

  /// The line that heads a block: [title], then [chip] in the column where
  /// the chips of such lines stand, [column]. A title that reaches the
  /// column pushes its chip to the right; nothing is cut. The title is
  /// [shown].
  String heading(String title, String chip, {required int column}) {
    final seen = shown(title);
    final gap = column - seen.length;
    return '${bold(seen)}${' ' * (gap < 2 ? 2 : gap)}$chip';
  }

  /// [text] as lines no wider than [width], broken between words. What
  /// stands between two backticks, such as a command, is kept on one line.
  /// The text is [shown], and so makes no line of its own.
  ///
  /// The first line starts with [first] and every later line with [rest],
  /// which is as many spaces as [first] is wide unless given. [paint] is
  /// applied to the words of each line and not to what the line starts
  /// with.
  List<String> wrapped(
    String text, {
    required String first,
    String? rest,
    String Function(String)? paint,
  }) {
    final later = rest ?? ' ' * first.length;
    final lines = <String>[];
    var start = first;
    var line = StringBuffer();
    void end() {
      final words = '$line';
      lines.add('$start${paint == null ? words : paint(words)}');
      start = later;
      line = StringBuffer();
    }

    for (final word in _unbreakable(shown(text))) {
      if (line.isNotEmpty &&
          start.length + line.length + 1 + word.length > width) {
        end();
      }
      if (line.isNotEmpty) line.write(' ');
      line.write(word);
    }
    if (line.isNotEmpty || lines.isEmpty) end();
    return lines;
  }

  /// The block of the configuration errors [errors], or `null` when there
  /// is none: a heading with their number, and each error by its options
  /// file and its key, with its message below.
  String? configurationErrors(
    Iterable<({String file, String? key, String message})> errors,
  ) {
    if (errors.isEmpty) return null;
    return [
      '${bold('Configuration errors')}  ${chip('${errors.length}')}',
      for (final error in errors) ...[
        '  ${red(failMark)} ${shown([error.file, ?error.key].join(': '))}',
        ...wrapped(error.message, first: '    '),
      ],
    ].join('\n');
  }

  /// The parts of [text] that a line is not broken in: its words, and
  /// what stands between two backticks with the words that touch it.
  static List<String> _unbreakable(String text) {
    final parts = <String>[];
    var inCode = false;
    for (final word in text.split(' ').where((word) => word.isNotEmpty)) {
      if (inCode) {
        parts.last = '${parts.last} $word';
      } else {
        parts.add(word);
      }
      if ('`'.allMatches(word).length.isOdd) inCode = !inCode;
    }
    return parts;
  }

  /// [count] of what [noun] names, as `1 file` or `3 files`.
  static String count(int count, String noun) =>
      count == 1 ? '1 $noun' : '$count ${noun}s';

  /// The first characters of the name of [commit]: enough to tell it by.
  static String shortCommit(String commit) => commit.length <= _shortCommit
      ? commit
      : commit.substring(0, _shortCommit);

  static const _shortCommit = 12;

  String _paint(String text, String code) =>
      colour ? '\x1B[${code}m$text\x1B[${_reset}m' : text;
}

/// What a person asked for with the `--color` option.
enum ColourChoice {
  /// The form follows where the text goes.
  auto,

  /// The form for a terminal, with colour, wherever the text goes.
  always,

  /// The plain form, wherever the text goes.
  never;

  /// The choice named [name], one of the names of the values.
  static ColourChoice named(String name) => values.byName(name);
}
