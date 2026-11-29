import 'package:assay/assay.dart';
import 'package:assay_cli/src/commands/config_checks.dart';
import 'package:assay_cli/src/commands/config_settings.dart';
import 'package:assay_cli/src/commands/version_agreement.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_page.dart';
import 'package:assay_cli/src/reporters/console_result_head.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';

/// A configuration as `config` prints it, in titled boxes of one width:
/// the head with the preset, the root options file and the versions; the
/// rules, each with its tier and its settings; the checks of the whole
/// project and the gate conditions, each a table of its keys; the excluded
/// paths; and a last box that says there is no configuration error, or
/// names each.
final class PrintedConfiguration {
  /// Creates the text of [_configuration], the configuration of
  /// [_project] read against [_rules], with the agreement of the versions
  /// [_versions], drawn on [_page].
  PrintedConfiguration(
    this._configuration,
    this._project,
    this._rules,
    this._versions,
    this._page, {
    required this.command,
    required this.verbose,
  });

  final Configuration _configuration;
  final Project _project;
  final RuleRegistry _rules;
  final VersionAgreement _versions;
  final ConsolePage _page;

  /// The command as a person calls it, which titles the head.
  final String command;

  /// Whether nothing is left out.
  final bool verbose;

  ConsoleStyle get _style => _page.style;

  /// The settings, printed as [verbose] says, each options file by its
  /// name.
  ConfigSettings get _settings =>
      ConfigSettings(_style, verbose: verbose, nameOf: _nameOf);

  @override
  String toString() => _page.drawn([
    _head(),
    _rulesBox(),
    for (final (title, checks) in checksOf(_configuration))
      ?_checksBox(title, checks),
    ?_gateConditionsBox(),
    _excludedPaths(),
    _closing(),
  ]);

  /// The head: the preset, the root options file, with nothing left out
  /// the rule map, and the versions.
  ConsoleBox _head() {
    final ruleMap = _configuration.ruleMapFile;
    return ConsoleBox(command, [
      ConsoleTable(
        const [TableColumn(''), TableColumn('', flexible: true)],
        [
          _field('Preset', switch (_configuration.preset) {
            null => 'none',
            final preset when preset.isDevelopmentVariant =>
              '${preset.name} (development variant)',
            final preset => preset.name,
          }),
          _field('Options', _nameOf(_configuration.optionsFile)),
          if (verbose)
            _field('Rule map', ruleMap == null ? 'none' : _nameOf(ruleMap)),
          ..._versionRows(),
        ],
      ),
    ]);
  }

  /// The row of [label] with [value], painted with [paint] where it is
  /// given.
  CellRow _field(String label, String value, {Paint? paint}) => CellRow([
    Span(label, paint: _style.dim),
    Span.verbatim(value, paint: paint),
  ]);

  /// The version of the program beside the one of the `assay_lints` package
  /// the project resolves: in the colour of what is in order, with its
  /// mark, where they are the same, and else in the colour of what makes
  /// nothing fail, with its mark, and what follows below it.
  List<TableRow> _versionRows() {
    final program = 'assay_cli ${_versions.program}';
    final project = _versions.project;
    final consequence = _versions.consequence;
    if (project == null) {
      const none = 'the project resolves no assay_lints package';
      return [
        _field('Versions', _style.joined([program, none])),
      ];
    }
    if (consequence == null) {
      return [
        _field(
          'Versions',
          '$program = assay_lints $project  ${_style.passMark}',
          paint: _style.green,
        ),
      ];
    }
    return [
      _field(
        'Versions',
        '$program ${_style.differs} assay_lints $project  '
            '${_style.noticeMark}',
        paint: _style.yellow,
      ),
      TextRow([Span('They differ, $consequence')], under: 1),
    ];
  }

  /// The box of the rules: those that are on, each with its settings below
  /// it, then those that are switched off, then those the rule map does
  /// not switch on, each with its tier.
  ConsoleBox _rulesBox() {
    List<RuleConfiguration> rulesIn(RuleState state) => [
      for (final rule in _configuration.rules)
        if (rule.state.value == state) rule,
    ];
    final on = rulesIn(RuleState.on);
    final off = rulesIn(RuleState.switchedOff);
    final notInRuleMap = rulesIn(RuleState.notSwitchedOn);
    return ConsoleBox(
      'Rules',
      [
        ConsoleTable(_ruleColumns, [
          for (final rule in on) ..._onRows(rule),
          for (final rule in off)
            _ruleRow(
              Span(_style.offMark, paint: _style.yellow),
              rule,
              'off in ${_settings.fileOf(rule.state)}',
            ),
          ..._notInRuleMapRows(
            notInRuleMap,
            afterOthers: on.isNotEmpty || off.isNotEmpty,
          ),
        ]),
      ],
      right: _style.joined([
        '${on.length} on',
        '${off.length} off',
        if (notInRuleMap.isNotEmpty) '${notInRuleMap.length} $_notInRuleMap',
      ]),
    );
  }

  /// The rows of [rules], which the rule map does not switch on: a
  /// sub-heading with their number, a blank row before it [afterOthers],
  /// and under it each rule with its tier.
  List<TableRow> _notInRuleMapRows(
    List<RuleConfiguration> rules, {
    required bool afterOthers,
  }) => [
    if (rules.isNotEmpty) ...[
      if (afterOthers) const GapRow(),
      TextRow([
        Span('Not in the rule map', paint: _style.bold),
        Span(
          ConsoleStyle.count(rules.length, 'rule'),
          paint: _style.dim,
          gap: 2,
        ),
      ]),
      for (final rule in rules)
        _ruleRow(Span(_style.offMark, paint: _style.dim), rule),
    ],
  ];

  /// The columns of the table of the rules: the mark of whether a rule is
  /// on, its name, its tier, and why it is off.
  static const _ruleColumns = [
    TableColumn(''),
    TableColumn('Rule'),
    TableColumn('Tier'),
    TableColumn(''),
  ];

  /// The rows of [rule], which is on: its own, and its settings below it.
  List<TableRow> _onRows(RuleConfiguration rule) => [
    _ruleRow(Span(_style.onMark, paint: _style.green), rule),
    ..._settings.textRows(
      _settings.of(
        rule.parameterValues,
        _rules.find(rule.name)?.parameterSchema,
      ),
      under: 1,
    ),
  ];

  /// The row of [rule] behind [mark], with its tier and [note].
  CellRow _ruleRow(Span mark, RuleConfiguration rule, [String note = '']) =>
      CellRow([
        mark,
        Span(rule.name),
        Span(_rules.find(rule.name)?.tier.name ?? ''),
        Span(note, paint: _style.dim),
      ]);

  static const _notInRuleMap = 'not in the rule map';

  /// The box of the gate conditions: how many there are, the keys directly
  /// under `assay.gate`, which are no condition, and under the measure they
  /// are on, coverage and duplication, their keys. In the summary a key is there only where the
  /// project set it not at its default, a measure only where it set a key
  /// of it so, and the box is `null` where it set none.
  ConsoleBox? _gateConditionsBox() {
    final conditions = _configuration.gateConditions;
    final direct = _settings.of(conditions.directValues, _directKeys);
    final measures = [
      for (final (measure, values, keys) in [
        ('coverage', conditions.coverageValues, _coverageKeys),
        ('duplication', conditions.duplicationValues, _duplicationKeys),
      ])
        if (_settings.of(values, keys) case final settings
            when verbose || settings.isNotEmpty)
          (measure, settings),
    ];
    if (direct.isEmpty && measures.isEmpty) return null;
    return ConsoleBox('Gate conditions', [
      _settingsTable([
        ..._settings.cellRows(direct),
        for (final (measure, settings) in measures) ...[
          TextRow([Span(measure, paint: _style.bold)], indent: -_keysIn),
          ..._settings.cellRows(settings),
        ],
      ]),
    ], right: ConsoleStyle.count(conditions.written, 'condition'));
  }

  /// The keys directly under `assay.gate`, by their names.
  static const _directKeys = RuleParameterSchema(
    GateConditionsConfiguration.directKeys,
  );

  /// The keys of the gate conditions on coverage, by their names.
  static const _coverageKeys = RuleParameterSchema(
    GateConditionsConfiguration.coverageKeys,
  );

  /// The keys of the gate conditions on duplication, by their names.
  static const _duplicationKeys = RuleParameterSchema(
    GateConditionsConfiguration.duplicationKeys,
  );

  /// The box titled [title] of [checks], each with its keys, or `null` in
  /// the summary when the project left every key of every check at its
  /// default.
  ConsoleBox? _checksBox(String title, List<ConfiguredCheck> checks) {
    final rows = [
      for (final (:name, :enabled, :values, :schema) in checks)
        if (!enabled.value)
          TextRow([
            Span(_style.offMark, paint: _style.yellow),
            Span(name),
            Span(
              'off in ${_settings.fileOf(enabled)}',
              paint: _style.dim,
              gap: 2,
            ),
          ], indent: -_keysIn)
        else ...[
          TextRow([
            Span(_style.onMark, paint: _style.green),
            Span(name),
          ], indent: -_keysIn),
          ..._settings.cellRows(_settings.of(values, schema)),
        ],
    ];
    final off = checks.where((configured) => !configured.enabled.value);
    final anyKey = rows.length > checks.length;
    if (!verbose && off.isEmpty && !anyKey) return null;
    return ConsoleBox(
      title,
      [_settingsTable(rows, named: anyKey)],
      right: _style.joined([
        '${checks.length - off.length} on',
        '${off.length} off',
      ]),
    );
  }

  /// How far in the table of the keys stands from the names of the checks
  /// and the measures they are of: the mark of a check and a space.
  static const _keysIn = 2;

  /// The table of [rows], the keys of checks or of gate conditions under
  /// what they are of: the key, the value and, when nothing is left out,
  /// where it came from; with no header where none is [named].
  ConsoleTable _settingsTable(List<TableRow> rows, {bool named = true}) =>
      ConsoleTable(
        [
          TableColumn(named ? 'Key' : ''),
          TableColumn(named ? 'Value' : ''),
          if (verbose) TableColumn(named ? 'Set in' : ''),
        ],
        rows,
        indent: _keysIn,
      );

  /// The box of the excluded paths: the patterns of `assay.exclude` and
  /// those of `analyzer.exclude`.
  ConsoleBox _excludedPaths() {
    final assay = _configuration.exclude;
    final byFile = <Uri, List<String>>{};
    for (final declared in _configuration.analyzerExclude) {
      (byFile[declared.file] ??= []).add(declared.pattern);
    }
    final analyzer = [
      for (final declared in _configuration.analyzerExclude) declared.pattern,
    ];
    final count = assay.value.length + analyzer.length;
    return ConsoleBox('Excluded paths', [
      ConsoleTable(
        [
          const TableColumn('Engine'),
          const TableColumn('Patterns'),
          if (verbose) const TableColumn('Set in'),
        ],
        [
          if (!verbose) ...[
            CellRow([const Span('assay'), _shortened(assay.value)]),
            CellRow([const Span('analyzer'), _shortened(analyzer)]),
          ] else ...[
            ..._patterns('assay', assay.value, _settings.originOf(assay)),
            if (byFile.isEmpty) const CellRow([Span('analyzer'), Span('none')]),
            for (final MapEntry(key: file, value: patterns) in byFile.entries)
              ..._patterns('analyzer', patterns, _nameOf(file)),
          ],
        ],
      ),
    ], right: ConsoleStyle.count(count, 'pattern'));
  }

  /// The first two of [patterns], each whole whatever it holds, and how
  /// many more there are.
  static Span _shortened(List<String> patterns) => Span.verbatim(
    patterns.isEmpty
        ? 'none'
        : [
            ...patterns.take(2),
            if (patterns.length > 2) '+${patterns.length - 2}',
          ].join('  '),
  );

  /// The rows of [patterns] of the engine [engine], declared in [origin]:
  /// every one in a row of its own, whole whatever it holds, and the first
  /// with the engine and the origin.
  List<CellRow> _patterns(
    String engine,
    List<String> patterns,
    String origin,
  ) => [
    for (final (index, pattern)
        in (patterns.isEmpty ? ['none'] : patterns).indexed)
      CellRow([
        Span(index == 0 ? engine : ''),
        Span.verbatim(pattern),
        Span(index == 0 ? origin : '', paint: _style.dim),
      ]),
  ];

  /// The last box: the configuration errors, each with its file and its
  /// key, or that there is none.
  ConsoleBox _closing() =>
      ResultHead(_style).configurationErrors([
        for (final error in _configuration.errors)
          (
            file: _project.nameOf(error.file),
            key: error.key,
            message: error.message,
          ),
      ]) ??
      ConsoleBox(
        '${_style.passMark} No configuration errors',
        const [],
        tone: BoxTone.inOrder,
      );

  /// The name of the file at [address] as it is printed: a name is text
  /// that a project holds, and is shown as such.
  String _nameOf(Uri address) => ConsoleStyle.shown(_project.nameOf(address));
}
