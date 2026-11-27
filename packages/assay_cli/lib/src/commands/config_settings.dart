import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';

/// One setting of a rule, of a check of the whole project or of the gate
/// conditions on a measure, as `config` prints it: its key, its value as
/// an options file writes it, and the file it came from, or `null` where
/// the summary does not say.
///
/// A value laid over its default part by part, such as the limits of
/// `oversized_assets`, is a setting of its key with no value, followed by
/// a setting for each part, keyed by the name of the part.
typedef PrintedSetting = ({
  String key,
  String? value,
  String? origin,
  bool part,
});

/// The settings of the rules, the checks and the gate conditions as
/// `config` prints them: in the summary those whose value is not the
/// default, and when nothing is left out every one with the file its
/// value came from.
final class ConfigSettings {
  /// Creates the settings drawn in [style], with nothing left out where
  /// [verbose], and each options file named as [nameOf] names it.
  const ConfigSettings(
    this.style, {
    required this.verbose,
    required this.nameOf,
  });

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// Whether nothing is left out.
  final bool verbose;

  /// The name of the options file at an address, as it is printed.
  final String Function(Uri file) nameOf;

  /// The settings of [values], the rule parameters of a rule or of a check
  /// that is on, or the gate conditions on a measure, whose schema is
  /// [schema]: every one when nothing is left out, and else those whose
  /// value is not the default. Whether a rule is on is what its mark says,
  /// and is none of them.
  List<PrintedSetting> of(
    Map<String, ConfiguredValue<Object>> values,
    RuleParameterSchema? schema,
  ) => [
    for (final MapEntry(key: parameter, :value) in values.entries)
      if (parameter != RuleParameterSchema.enabled.name)
        if (verbose)
          ..._everyPartOf(parameter, value, schema?.find(parameter))
        else if (!_isDefault(value, schema?.find(parameter)))
          (
            key: parameter,
            value: _written(value.value),
            origin: null,
            part: false,
          ),
  ];

  /// The settings of the rule parameter named [name], whose kind is
  /// [kind], when nothing is left out: its [value] with the file it came
  /// from, or, of a value laid over its default part by part, each part
  /// with the file it came from.
  List<PrintedSetting> _everyPartOf(
    String name,
    ConfiguredValue<Object> value,
    RuleParameter<Object>? kind,
  ) {
    final parts = kind?.partsOf(value.value);
    if (parts == null) {
      return [
        (
          key: name,
          value: _written(value.value),
          origin: originOf(value),
          part: false,
        ),
      ];
    }
    return [
      (key: name, value: null, origin: null, part: false),
      for (final MapEntry(key: part, value: written) in parts.entries)
        (
          key: part,
          value: _written(written),
          origin: switch (value.fileOfPart[part]) {
            final file? => nameOf(file),
            null => 'default',
          },
          part: true,
        ),
    ];
  }

  /// The rows of [settings] below the rule in the column at [under], as
  /// secondary text: each its key and value, and where it came from in
  /// brackets; a part further in.
  List<TableRow> textRows(
    List<PrintedSetting> settings, {
    required int under,
  }) => [
    for (final (:key, :value, :origin, :part) in settings)
      TextRow(
        [
          Span(value == null ? '$key:' : '$key: $value', paint: style.dim),
          if (origin != null) Span('($origin)', paint: style.dim, gap: 2),
        ],
        under: under,
        indent: part ? _partIndent : _settingIndent,
      ),
  ];

  /// How far a setting stands in from the start of its rule, and a part
  /// from it.
  static const _settingIndent = 2;
  static const int _partIndent = 2 * _settingIndent;

  /// The rows of [settings] in a table of the key, the value and where it
  /// came from. The parts of a value stand in the column of the value,
  /// each with its name, the first in the row of the key.
  List<CellRow> cellRows(List<PrintedSetting> settings) {
    final rows = <CellRow>[];
    String? keyOfParts;
    for (final (:key, :value, :origin, :part) in settings) {
      if (value == null) {
        keyOfParts = key;
        continue;
      }
      rows.add(
        CellRow([
          Span(part ? keyOfParts ?? '' : key),
          Span(part ? '$key: $value' : value),
          Span(origin ?? '', paint: style.dim),
        ]),
      );
      if (part) keyOfParts = '';
    }
    return rows;
  }

  /// Where [value] came from: the options file that sets it, or `default`.
  String originOf(ConfiguredValue<Object> value) =>
      value.isDefault ? 'default' : fileOf(value);

  /// The options file that sets [value], which is not a default.
  String fileOf(ConfiguredValue<Object> value) {
    final file = value.file;
    return file == null ? 'no options file' : nameOf(file);
  }

  /// The [value] of a rule parameter as it is printed: as an options file
  /// writes it, and a limit, a threshold or a ceiling that is none in
  /// words, since there is nothing an options file writes for it.
  static String _written(Object value) => switch (value) {
    Limit(max: null) ||
    Threshold(least: null) ||
    Ceiling(most: null) => '$value',
    _ => jsonEncode(value),
  };

  /// Whether [value] is the value [parameter] has when no project chooses
  /// one. Where the rule parameter is not known, it is whether no options
  /// file sets the value.
  static bool _isDefault(
    ConfiguredValue<Object> value,
    RuleParameter<Object>? parameter,
  ) => parameter == null
      ? value.isDefault
      : jsonEncode(value.value) == jsonEncode(parameter.defaultValue);
}
