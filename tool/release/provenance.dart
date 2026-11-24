/// The provenance check: nothing in the repository names the package that
/// assay was written without, by its name or by its abbreviation.
///
/// The check holds neither: they would be a trace of their own. It takes
/// them, when it runs, from the environment variable [provenanceVariable],
/// which in CI is filled from a secret of the repository of the same name.
library;

/// The environment variable that holds the names the check looks for, one
/// per line or separated by commas.
const provenanceVariable = 'ASSAY_PROVENANCE_TERMS';

/// The names in [value], the text of [provenanceVariable]: each line and
/// each part between commas, without the spaces around it, the empty ones
/// left out. None when [value] is null.
List<String> provenanceTermsOf(String? value) => [
  for (final part in (value ?? '').split(RegExp('[,\n]')))
    if (part.trim().isNotEmpty) part.trim(),
];

/// The pattern that finds [term] in a text: in any case, with its words
/// written together or apart by `_`, `-`, `.` or a space, and not as a part
/// of a longer word. A word ends where no letter or digit follows, where a
/// digit follows a letter or a letter a digit, where an uppercase letter
/// follows a lowercase one, as in camelCase, and before the last of a run
/// of uppercase letters that a lowercase one follows, as in `HTTPClient`.
///
/// The pattern is case-sensitive and spells each letter of [term] in both
/// cases, so that the boundaries tell the cases apart.
RegExp patternOfTerm(String term) {
  final words = [
    for (final word in term.split(RegExp(r'[\s_.\-]+')))
      if (word.isNotEmpty) _caseless(word),
  ];
  return RegExp('$_starts${words.join(r'[\s_.\-]?')}$_ends');
}

/// The start of a word, before the place it stands at.
const _starts =
    '(?:(?<![A-Za-z0-9])|(?<=[0-9])(?=[A-Za-z])|(?<=[A-Za-z])(?=[0-9])'
    '|(?<=[a-z])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z]))';

/// The end of a word, after the place it stands at.
const _ends =
    '(?:(?![A-Za-z0-9])|(?<=[A-Za-z])(?=[0-9])|(?<=[0-9])(?=[A-Za-z])'
    '|(?<=[a-z])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z]))';

/// [word] as a pattern that matches it in any case.
String _caseless(String word) => [
  for (final char in word.split(''))
    if (char.toLowerCase() == char.toUpperCase())
      RegExp.escape(char)
    else
      '[${char.toLowerCase()}${char.toUpperCase()}]',
].join();

/// Where a supplied name was found: the file, by its path in the
/// repository, the line, from 1, or 0 for the path itself, or
/// [inTheBytes] for the content of a file that is not text, and which of
/// the names it was, from 1. The name itself is not kept, so that what
/// the check prints does not repeat it: for a name in the path, the path
/// is kept with every supplied name in it blanked.
typedef Naming = ({String file, int line, int term});

/// The line of a [Naming] in the content of a file that is not text,
/// whose bytes are searched for the ASCII form of the name.
const inTheBytes = -1;

/// The content of a file: its text, or for a file that is not text its
/// bytes, each read as one character.
typedef Content = ({String text, bool isText});

/// Every place where one of [patterns] matches the path [file] or its
/// [content].
List<Naming> namingsIn(String file, Content content, List<RegExp> patterns) => [
  for (final (index, pattern) in patterns.indexed) ...[
    if (pattern.hasMatch(file))
      (file: blanked(file, patterns), line: 0, term: index + 1),
    if (!content.isText && pattern.hasMatch(content.text))
      (file: file, line: inTheBytes, term: index + 1),
    if (content.isText)
      for (final (number, line) in content.text.split('\n').indexed)
        if (pattern.hasMatch(line))
          (file: file, line: number + 1, term: index + 1),
  ],
];

/// The text [text] with every match of [patterns] replaced by `…`.
String blanked(String text, List<RegExp> patterns) =>
    patterns.fold(text, (blanked, pattern) => blanked.replaceAll(pattern, '…'));

/// [naming] as one line for a person, which names the place and the
/// number of the name and not the name.
String describeNaming(Naming naming) => switch (naming.line) {
  0 => 'the path `${naming.file}` holds name ${naming.term}',
  inTheBytes => 'the bytes of ${naming.file} hold name ${naming.term}',
  _ => '${naming.file}:${naming.line} holds name ${naming.term}',
};
