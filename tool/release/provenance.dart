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
/// of a longer word: no letter or digit stands right before or after it.
RegExp patternOfTerm(String term) {
  final words = [
    for (final word in term.split(RegExp(r'[\s_.\-]+')))
      if (word.isNotEmpty) RegExp.escape(word),
  ];
  return RegExp(
    '(?<![A-Za-z0-9])${words.join(r'[\s_.\-]?')}(?![A-Za-z0-9])',
    caseSensitive: false,
  );
}

/// Where a supplied name was found: the file, by its path in the
/// repository, the line, from 1, or 0 for the path itself, and which of
/// the names it was, from 1. The name itself is not kept, so that what
/// the check prints does not repeat it: for a name in the path, the path
/// is kept with every supplied name in it blanked.
typedef Naming = ({String file, int line, int term});

/// Every place where one of [patterns] matches the path [file] or its
/// content [text]; [text] is null for a file that is not text.
List<Naming> namingsIn(String file, String? text, List<RegExp> patterns) => [
  for (final (index, pattern) in patterns.indexed) ...[
    if (pattern.hasMatch(file))
      (file: _blanked(file, patterns), line: 0, term: index + 1),
    if (text != null)
      for (final (number, line) in text.split('\n').indexed)
        if (pattern.hasMatch(line))
          (file: file, line: number + 1, term: index + 1),
  ],
];

/// The text [file] with every match of [patterns] replaced by `…`.
String _blanked(String file, List<RegExp> patterns) =>
    patterns.fold(file, (blanked, pattern) => blanked.replaceAll(pattern, '…'));

/// [naming] as one line for a person, which names the place and the
/// number of the name and not the name.
String describeNaming(Naming naming) => naming.line == 0
    ? 'the path `${naming.file}` holds name ${naming.term}'
    : '${naming.file}:${naming.line} holds name ${naming.term}';
