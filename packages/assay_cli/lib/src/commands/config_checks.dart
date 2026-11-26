import 'package:assay/assay.dart';

/// A check of the whole project as `config` prints it: its name, whether it
/// is on, its keys in effect and their schema, where it has one.
typedef ConfiguredCheck = ({
  String name,
  ConfiguredValue<bool> enabled,
  Map<String, ConfiguredValue<Object>> values,
  RuleParameterSchema? schema,
});

/// The blocks of checks of the whole project that `config` prints, each by
/// its title with its checks in their order: the cross-file checks, the
/// asset checks and the project-file checks of [configuration].
List<(String, List<ConfiguredCheck>)> checksOf(Configuration configuration) => [
  (
    'Cross-file checks',
    [
      for (final configured in configuration.crossFileChecks)
        (
          name: configured.check.key,
          enabled: configured.enabled,
          values: configured.parameterValues,
          schema: configured.check.parameterSchema,
        ),
    ],
  ),
  (
    'Asset checks',
    [
      for (final configured in configuration.assetChecks)
        (
          name: configured.check.key,
          enabled: configured.enabled,
          values: configured.parameterValues,
          schema: configured.check.parameterSchema,
        ),
    ],
  ),
  (
    'Project-file checks',
    [
      for (final configured in configuration.projectFileChecks)
        (
          name: configured.check.key,
          enabled: configured.enabled,
          values: configured.parameterValues,
          schema: configured.check.parameterSchema,
        ),
    ],
  ),
];
