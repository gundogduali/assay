/// Dart texts for the tests of the detection of duplicated code, and their
/// tokens read through the analyzer's parser in memory.
library;

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:assay_cli/src/duplication/clone_detection.dart';
import 'package:assay_cli/src/duplication/code_tokens.dart';

/// The tokens of several texts, read with one dictionary, each text by the
/// name of its file.
final class TokensOfTexts {
  /// Reads the tokens of [texts], in the order of the map.
  TokensOfTexts(Map<String, String> texts) : names = texts.keys.toList() {
    final words = TokenDictionary();
    tokens = [for (final text in texts.values) tokensOf(text, words)];
  }

  /// The names of the files, in the order of [tokens].
  final List<String> names;

  /// The tokens of each file.
  late final List<CodeTokens> tokens;

  /// [copy] as `<name>:<first line>-<last line>`.
  String placeOf(BlockCopy copy) {
    final file = tokens[copy.file];
    final first = file.firstLineOf(copy.firstToken);
    return '${names[copy.file]}:$first-${file.lastLineOf(copy.lastToken)}';
  }
}

/// The tokens of [text], read with [words].
CodeTokens tokensOf(String text, TokenDictionary words) {
  final parsed = parseString(content: text, throwIfDiagnostics: false);
  return CodeTokens.of(parsed.unit, parsed.lineInfo, words);
}

/// The text of a file of [lines], each ended by a line break.
String linesText(List<String> lines) => lines.map((line) => '$line\n').join();

/// The number of tokens of the text of a [CardText]: `Widget`, its name,
/// and the 119 tokens of the run that follows the name.
const int cardTokens = 121;

/// A function of 21 lines that builds a card widget, with what of it the
/// copies of a test vary.
final class CardText {
  /// Creates the function [name]: [title] and [size] are a text and a
  /// number in it, [row], [alignment] and [field] a widget, a named
  /// argument and a field it names.
  const CardText({
    this.name = 'profileCard',
    this.title = "'Ada Lovelace'",
    this.size = '32',
    this.row = 'Row',
    this.alignment = 'crossAxisAlignment',
    this.field = 'name',
  });

  final String name;
  final String title;
  final String size;
  final String row;
  final String alignment;
  final String field;

  /// The text of the function.
  String get text => linesText([
    'Widget $name(BuildContext context, User user) {',
    '  final theme = Theme.of(context);',
    '  return Card(',
    '    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),',
    '    child: Padding(',
    '      padding: const EdgeInsets.all(12),',
    '      child: $row(',
    '        children: [',
    '          Icon(Icons.person, size: $size),',
    '          Text(user.$field, style: theme.textTheme.titleMedium),',
    '          Expanded(',
    '            child: Column(',
    '              $alignment: CrossAxisAlignment.start,',
    '              children: [Text($title), Text(user.email)],',
    '            ),',
    '          ),',
    '        ],',
    '      ),',
    '    ),',
    '  );',
    '}',
  ]);

  /// The same tokens as [text], on 7 lines.
  String get compact => linesText([
    'Widget $name(BuildContext context, User user) {',
    '  final theme = Theme.of(context); return Card(margin: const '
        'EdgeInsets.symmetric(horizontal: 16, vertical: 8),',
    '    child: Padding(padding: const EdgeInsets.all(12), child: $row(',
    '      children: [Icon(Icons.person, size: $size), Text(user.$field, '
        'style: theme.textTheme.titleMedium), Expanded(child: Column(',
    '        $alignment: CrossAxisAlignment.start, children: '
        '[Text($title), Text(user.email)])),',
    '      ])));',
    '}',
  ]);
}

/// The tokens of the text of a [CardText] on 22 lines, with comments and blank lines
/// added, the indentation and the line breaks changed, and trailing commas
/// added and taken out.
String reformattedCardText() => linesText([
  'Widget profileCard(BuildContext context, User user) {',
  '  // The theme of the card.',
  '  final theme = Theme.of(context);',
  '',
  '  return Card(',
  '      margin: const EdgeInsets.symmetric(',
  '          horizontal: 16, vertical: 8),',
  '      child: Padding(',
  '          padding: const EdgeInsets.all(12),',
  '          child: Row(children: [',
  '            Icon(Icons.person, size: 32),',
  '            Text(user.name, style: theme.textTheme.titleMedium),',
  '            /* The details. */',
  '            Expanded(',
  '                child: Column(',
  '                    crossAxisAlignment: CrossAxisAlignment.start,',
  '                    children: [',
  "                  Text('Ada Lovelace'),",
  '                  Text(user.email,),',
  '                ])),',
  '          ])));',
  '}',
]);

/// A function [name] of [count] statements, `a<i>(b<i>, c<i>);` with `i`
/// from [from] on, one on each line from the second: seven tokens each,
/// all of them names of their own but for the punctuation. The statement
/// numbered [renamed] passes `x<i>` for `b<i>`, in the middle of its line.
String statementsText(
  int count, {
  int from = 0,
  String name = 'f',
  int? renamed,
}) => linesText([
  'void $name() {',
  for (var i = from; i < from + count; i++)
    '  a$i(${i == renamed ? 'x' : 'b'}$i, c$i);',
  '}',
]);

/// A function whose body is [times] times the same [count] statements of
/// [statementsText], one after the other.
String repeatedText({required int times, required int count}) => linesText([
  'void f() {',
  for (var time = 0; time < times; time++)
    for (var i = 0; i < count; i++) '  a$i(b$i, c$i);',
  '}',
]);

/// A file of 30 imports and an empty main function.
String importsText() => linesText([
  for (var i = 0; i < 30; i++) "import 'package:p$i/p$i.dart';",
  'void main() {}',
]);

/// A list of 25 times a spacer and a text, of 300 tokens: 16 distinct
/// ones.
String spacedTextsList() => linesText([
  'final children = [',
  for (var i = 0; i < 25; i++) ...[
    '  const SizedBox(height: 8),',
    "  Text('item $i'),",
  ],
  '];',
]);

/// A class [name] of 20 fields of text, `f0` on, with what copies a
/// value field by field, in the order such a class is often written in:
/// its constructor, its fields, `copyWith`, `toJson`, `fromJson`, `==` and
/// `hashCode`, each part of them on a line of its own. Two such classes of
/// other names hold the same tokens between their names, all of a few
/// shapes.
String valueClassText(String name) {
  final all = [for (var i = 0; i < _valueFields; i++) 'f$i'];
  return linesText([
    'class $name {',
    '  const $name({',
    for (final field in all) '    required this.$field,',
    '  });',
    for (final field in all) '  final String $field;',
    '  $name copyWith({',
    for (final field in all) '    String? $field,',
    '  }) => $name(',
    for (final field in all) '    $field: $field ?? this.$field,',
    '  );',
    '  Map<String, Object?> toJson() => {',
    for (final field in all) "    '$field': $field,",
    '  };',
    '  factory $name.fromJson(Map<String, Object?> json) => $name(',
    for (final field in all) "    $field: json['$field'] as String,",
    '  );',
    '  @override',
    '  bool operator ==(Object other) =>',
    '      other is $name',
    for (final field in all) '      && other.$field == $field',
    '      ;',
    '  @override',
    '  int get hashCode => Object.hashAll([',
    for (final field in all) '    $field,',
    '  ]);',
    '}',
  ]);
}

/// [text] as a section of generated code, between the comments that begin
/// and end one.
String generatedSectionText(String text) => linesText([
  '// BEGIN GENERATED TOKEN PROPERTIES - Card',
  text,
  '// END GENERATED TOKEN PROPERTIES - Card',
]);

/// [text], the text of a [CardText], with a section of generated code of
/// three lines put into its list of children after its tenth line, so that
/// its first ten lines and its last eleven are those of [text].
String cardWithGeneratedSection(String text) {
  final lines = text.split('\n');
  return linesText([
    ...lines.take(10),
    '          // BEGIN GENERATED ICONS',
    '          Icon(Icons.star),',
    '          // END GENERATED ICONS',
    ...lines.skip(10).take(11),
  ]);
}

/// The number of fields of the class of [valueClassText].
const int _valueFields = 20;
