import 'package:assay/assay.dart';
import 'package:assay_cli/src/init/same_in_order.dart';
import 'package:meta/meta.dart';
import 'package:yaml/yaml.dart';

/// What adopting a preset does to the text of a root options file.
@immutable
sealed class PresetAdoption {
  const PresetAdoption();
}

/// The options file adopts the preset once it holds [text].
final class PresetAdopted extends PresetAdoption {
  /// Creates the outcome of a text that was changed.
  const PresetAdopted(this.text, {this.replaced});

  /// The new text of the options file: the text it had, with the address of
  /// the preset written into its `include:`.
  final String text;

  /// The preset of assay the file included before, whose address the new
  /// one took the place of; `null` when it included none.
  final Preset? replaced;
}

/// The options file includes the preset already, and stays as it is.
final class PresetAlreadyAdopted extends PresetAdoption {
  /// Creates the outcome of a text that needs no change.
  const PresetAlreadyAdopted();
}

/// The options file stays as it is, because the address cannot be written
/// into it safely.
final class PresetAdoptionRefused extends PresetAdoption {
  /// Creates the outcome of a text that is not changed.
  const PresetAdoptionRefused(this.reason);

  /// Why: a clause that goes on a sentence which names the file, such as
  /// "it cannot be read as YAML".
  final String reason;
}

/// Writes the address of [preset] into the `include:` of [text], the text
/// of a root options file, or `null` for a project that has no such file.
///
/// The text is edited, not written anew: every comment, every other key and
/// the order of everything stay as they are. The files the options file
/// includes already stay included, and the preset is included after them,
/// so that what it sets is in effect. Another preset of assay gives its
/// place to this one. An `include:` of one address becomes a list where a
/// second address joins it.
///
/// Nothing is written where the edit is not known to be safe: into a text
/// that is not YAML, into one that is not a block of top-level keys, and
/// into an `include:` in a form the edit does not know. Nothing is written
/// either into a file with a `plugins.assay` entry of its own, which would
/// replace the rule map of the preset whole. Whatever the edit gives is read
/// again and compared with what it should hold, and a text that fails the
/// comparison is refused as well.
PresetAdoption adoptPreset(String? text, Preset preset) {
  final address = '${preset.address}';
  if (text == null) return PresetAdopted('include: $address\n');

  final YamlNode document;
  try {
    document = loadYamlNode(text);
  } on YamlException catch (exception) {
    return PresetAdoptionRefused(
      'it cannot be read as YAML (${exception.message} at line '
      '${(exception.span?.start.line ?? 0) + 1})',
    );
  }
  final edit = _Edit(text, address);
  if (document case YamlScalar(value: null)) {
    // A file that holds nothing, or comments only.
    return edit.checked(edit.appended(), before: null, includes: [address]);
  }
  if (document is! YamlMap || document.style != CollectionStyle.BLOCK) {
    return const PresetAdoptionRefused(
      'it is not written as a block of top-level keys, the one form a line '
      'can be added to without rewriting the file',
    );
  }
  if (document.nodes['plugins'] case final YamlMap plugins
      when plugins.containsKey('assay')) {
    return const PresetAdoptionRefused(
      'it has a `plugins.assay` entry of its own, which would replace the '
      "preset's entry whole and with it the list of the rules that are on. "
      'Remove the entry; a rule is switched off or tuned under the `assay:` '
      'key',
    );
  }

  return _adoptedIn(document, edit, preset);
}

/// The one preset of assay that [text], the text of a root options file,
/// includes, or `null` where it includes none, more than one or the text
/// cannot be read as YAML; `null` too for a project with no such file.
Preset? includedPreset(String? text) {
  if (text == null) return null;
  final YamlNode document;
  try {
    document = loadYamlNode(text);
  } on YamlException {
    // A text that is not YAML includes nothing that can be told.
    return null;
  }
  final entry = document is YamlMap ? _includeOf(document) : null;
  final presets = {
    for (final one in switch (entry) {
      (:final value, key: _) => _addressesIn(value) ?? const <YamlScalar>[],
      null => const <YamlScalar>[],
    })
      ?_presetAt(one.value),
  };
  return presets.length == 1 ? presets.single : null;
}

/// Writes the address of [preset] into the `include:` of [document], the
/// block of top-level keys that the text of [edit] holds.
PresetAdoption _adoptedIn(YamlMap document, _Edit edit, Preset preset) {
  final address = edit.address;
  final entry = _includeOf(document);
  if (entry == null) {
    return edit.checked(
      edit.beforeFirstKey(document),
      before: document,
      includes: [address],
    );
  }
  final included = _addressesIn(entry.value);
  if (included == null) {
    return const PresetAdoptionRefused(
      'its `include:` is neither one address nor a list of addresses',
    );
  }
  final presets = [
    for (final (index, one) in included.indexed)
      if (_presetAt(one.value) case final found?) (index: index, preset: found),
  ];
  if (presets.length > 1) {
    return _namesSeveral(presets.map((one) => one.preset));
  }
  if (presets case [(:final index, preset: final other)]) {
    if (other == preset) return const PresetAlreadyAdopted();
    return edit.checked(
      edit.inPlaceOf(included[index]),
      before: document,
      includes: [
        for (final (at, one) in included.indexed)
          if (at == index) address else one.value as String,
      ],
      replaced: other,
    );
  }
  return _joined(document, edit, entry, included);
}

/// The refusal of an `include:` that names [presets], more than one preset
/// of assay.
PresetAdoptionRefused _namesSeveral(Iterable<Preset> presets) =>
    PresetAdoptionRefused(
      'its `include:` names more than one preset of assay '
      '(${presets.map((one) => '`${one.name}`').join(', ')}). Leave the '
      'one the project adopts',
    );

/// Writes the address of [edit] after the addresses that [entry], the
/// `include:` of [document], names already, which are [included]: none of
/// them is a preset of assay.
PresetAdoption _joined(
  YamlMap document,
  _Edit edit,
  ({YamlNode key, YamlNode value}) entry,
  List<YamlScalar> included,
) => edit.checked(
  switch (entry.value) {
    final YamlList list => edit.asLastOf(list),
    final value => edit.asListWith(entry.key, value),
  },
  before: document,
  includes: [for (final one in included) one.value as String, edit.address],
);

/// The `include` key of [options] and its value, or `null` when the file
/// includes nothing.
({YamlNode key, YamlNode value})? _includeOf(YamlMap options) {
  for (final MapEntry(:key, :value) in options.nodes.entries) {
    if (key case YamlScalar(value: 'include')) return (key: key, value: value);
  }
  return null;
}

/// The addresses an `include:` names, one string or a list of strings, each
/// as it is written; `null` when [include] is neither.
List<YamlScalar>? _addressesIn(YamlNode include) => switch (include) {
  YamlScalar(value: String()) => [include],
  YamlList(:final nodes)
      when nodes.every((node) => node is YamlScalar && node.value is String) =>
    nodes.cast<YamlScalar>(),
  _ => null,
};

/// The preset of assay that [address] is the address of, or `null`.
Preset? _presetAt(Object? address) {
  for (final preset in Preset.values) {
    if ('${preset.address}' == address) return preset;
  }
  return null;
}

/// The edits of one options text that write [address] into it. Each gives
/// the new text, or `null` where the text is written in a form the edit
/// does not know.
final class _Edit {
  _Edit(this.text, this.address);

  final String text;
  final String address;

  /// The line break the text is written with.
  late final String _lineBreak = text.contains('\r\n') ? '\r\n' : '\n';

  /// The text with the `include:` line as its last line: for a text with no
  /// key at all.
  String appended() {
    final ended = text.isEmpty || text.endsWith('\n')
        ? text
        : '$text$_lineBreak';
    return '${ended}include: $address$_lineBreak';
  }

  /// The text with the `include:` line before its first key, below the
  /// comments that head the file, and an empty line after it.
  String? beforeFirstKey(YamlMap options) {
    final first = options.nodes.keys.first as YamlNode;
    final start = _lineStartBefore(first.span.start.offset);
    final indent = text.substring(start, first.span.start.offset);
    if (indent.trim().isNotEmpty) return null;
    return '${text.substring(0, start)}'
        '${indent}include: $address$_lineBreak$_lineBreak'
        '${text.substring(start)}';
  }

  /// The text with the address in the place of [other], an address the
  /// `include:` names.
  String inPlaceOf(YamlScalar other) => text.replaceRange(
    other.span.start.offset,
    other.span.end.offset,
    address,
  );

  /// The text with the address as the last entry of [list], the list of
  /// the `include:`.
  String? asLastOf(YamlList list) {
    if (list.style == CollectionStyle.FLOW) {
      if (list.nodes.isEmpty) {
        final (start, end) = (list.span.start.offset, list.span.end.offset);
        if (!RegExp(r'^\[\s*\]$').hasMatch(text.substring(start, end))) {
          return null;
        }
        return text.replaceRange(start, end, '[$address]');
      }
      final end = list.nodes.last.span.end.offset;
      return text.replaceRange(end, end, ', $address');
    }
    final last = list.nodes.last;
    if (_spansLines(last)) return null;
    final start = _lineStartBefore(last.span.start.offset);
    final dash = text.substring(start, last.span.start.offset);
    if (!RegExp(r'^[ \t]*-[ \t]+$').hasMatch(dash)) return null;
    final end = _lineEndAfter(last.span.end.offset);
    return text.replaceRange(end, end, '$_lineBreak$dash$address');
  }

  /// The text with the `include:` of one address, [value] under [key],
  /// written as a list of that address and this one.
  String? asListWith(YamlNode key, YamlNode value) {
    if (_spansLines(value)) return null;
    final (keyEnd, valueStart) = (key.span.end.offset, value.span.start.offset);
    // An alias is read as what its anchor holds, which stands before the
    // key: there is no address behind the key to make a list of.
    if (valueStart < keyEnd) return null;
    final between = text.substring(keyEnd, valueStart);
    if (!RegExp(r'^[ \t]*:[ \t]+$').hasMatch(between)) return null;
    final lineStart = _lineStartBefore(key.span.start.offset);
    final indent = text.substring(lineStart, key.span.start.offset);
    if (indent.trim().isNotEmpty) return null;
    final valueEnd = value.span.end.offset;
    final lineEnd = _lineEndAfter(valueEnd);
    final item = '$_lineBreak$indent  - ';
    return '${text.substring(0, keyEnd + between.indexOf(':') + 1)}'
        '$item${text.substring(valueStart, lineEnd)}'
        '$item$address'
        '${text.substring(lineEnd)}';
  }

  /// [edited] as the outcome of the edit, once it is read again and holds
  /// what it should: [includes] as the addresses of its `include:`, and
  /// every other key of [before] with the value it had, in the order it
  /// had. A text that does not is refused.
  PresetAdoption checked(
    String? edited, {
    required YamlMap? before,
    required List<String> includes,
    Preset? replaced,
  }) {
    const refused = PresetAdoptionRefused(
      'its `include:` is written in a form that cannot be changed without '
      'the risk of losing content',
    );
    if (edited == null) return refused;
    try {
      final after = loadYamlNode(edited);
      if (after is! YamlMap) return refused;
      final entry = _includeOf(after);
      final written = entry == null ? null : _addressesIn(entry.value);
      if (written == null ||
          !sameInOrder([for (final one in written) one.value], includes) ||
          !sameInOrder(_withoutInclude(after), _withoutInclude(before))) {
        return refused;
      }
    } on YamlException {
      return refused;
    }
    return PresetAdopted(edited, replaced: replaced);
  }

  bool _spansLines(YamlNode node) => node.span.start.line != node.span.end.line;

  /// Where the line of the character at [offset] starts.
  int _lineStartBefore(int offset) =>
      offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;

  /// Where the line of the character at [offset] ends, before its line
  /// break.
  int _lineEndAfter(int offset) {
    final feed = text.indexOf('\n', offset);
    if (feed < 0) return text.length;
    return feed > 0 && text[feed - 1] == '\r' ? feed - 1 : feed;
  }
}

/// The keys of [options] other than `include`, each with its value, in
/// their order.
List<Object?> _withoutInclude(YamlMap? options) => [
  if (options != null)
    for (final MapEntry(:key, :value) in options.entries)
      if (key != 'include') [key, value],
];
