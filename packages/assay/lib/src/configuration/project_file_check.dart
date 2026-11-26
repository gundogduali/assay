import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/security_class.dart';
import 'package:meta/meta.dart';

/// One of the five project-file checks: whole-project checks of files that
/// are no Dart source and that an app ships or is built with, the pubspec
/// and the declared assets, the Android manifest and its network security
/// configuration, and the `Info.plist` of iOS and macOS. They are run by the
/// command-line program alone.
///
/// They are a kind of their own. Each is advisory and has a security
/// class; none has a fix, and no suppression comment silences one of their
/// results, whose source is `project_file`: a check's `exclude` and the
/// baseline are the ways to keep one. Each is on under every preset unless
/// an options file switches it off.
enum ProjectFileCheck {
  /// Reports a secret in a file the app ships: the pubspec or a declared
  /// asset.
  secretInShippedFile('secret_in_shipped_file'),

  /// Reports a platform setting that lets the app send or load clear text
  /// over the network.
  cleartextTrafficAllowed('cleartext_traffic_allowed'),

  /// Reports an Android app that is debuggable in its release build.
  debuggableApp('debuggable_app'),

  /// Reports an Android app whose data the backup of the device copies
  /// without a rule of what it holds.
  appBackupAllowed('app_backup_allowed'),

  /// Reports an Android component that other apps can start without a
  /// permission.
  exportedComponentWithoutPermission('exported_component_without_permission');

  const ProjectFileCheck(this.key);

  /// The name of the project-file check under `assay.project_files`.
  final String key;

  /// The hosts beside the local ones that `cleartext_traffic_allowed` lets
  /// a platform setting reach over plain HTTP, as the rule parameter of the
  /// same name of the rule `cleartext_request` names them for a request.
  static const allowedHosts = StringListRuleParameter(
    name: 'allowed_hosts',
    defaultValue: [],
    description:
        'Further hosts that the app may reach over plain HTTP, beside the '
        'local hosts, such as a device on your local network; *.lan names '
        'every host below lan.',
  );

  /// The keys the check takes under `assay.project_files.<check>`:
  /// `enabled` and `exclude`, which every project-file check has, and its
  /// own after them. They are read and compared as the rule parameters of
  /// a rule are.
  RuleParameterSchema get parameterSchema => switch (this) {
    cleartextTrafficAllowed => const RuleParameterSchema([allowedHosts]),
    secretInShippedFile ||
    debuggableApp ||
    appBackupAllowed ||
    exportedComponentWithoutPermission => const RuleParameterSchema(),
  };

  /// What the check reports in the standard lists of weaknesses and of
  /// mobile risks, and how severe it is: what the SARIF reporter writes
  /// into the descriptor of the check.
  SecurityClass get security => switch (this) {
    secretInShippedFile => _shippedSecret,
    cleartextTrafficAllowed => _cleartextTraffic,
    debuggableApp => _debuggable,
    appBackupAllowed => _backup,
    exportedComponentWithoutPermission => _exportedComponent,
  };

  /// The security class of `secret_in_shipped_file`.
  static const _shippedSecret = SecurityClass([798, 540], MobileRisk.m1, 7.8);

  /// The security class of `cleartext_traffic_allowed`.
  static const _cleartextTraffic = SecurityClass([319], MobileRisk.m5, 5.9);

  /// The security class of `debuggable_app`.
  static const _debuggable = SecurityClass([489], MobileRisk.m8, 6.5);

  /// The security class of `app_backup_allowed`.
  static const _backup = SecurityClass([530], MobileRisk.m9, 3.9);

  /// The security class of `exported_component_without_permission`.
  static const _exportedComponent = SecurityClass([926], MobileRisk.m8, 5.3);

  /// The project-file check whose name is [key], or `null` when none has
  /// it.
  static ProjectFileCheck? named(String key) {
    for (final check in values) {
      if (check.key == key) return check;
    }
    return null;
  }
}

/// The configuration in effect for one project-file check.
@immutable
final class ProjectFileCheckConfiguration {
  /// Creates the configuration of [check], whose keys in effect are
  /// [parameterValues], each with the file it came from.
  ProjectFileCheckConfiguration({
    required this.check,
    required Map<String, ConfiguredValue<Object>> parameterValues,
  }) : parameterValues = Map.unmodifiable(parameterValues),
       parameters = RuleParameters(check.parameterSchema, {
         for (final MapEntry(:key, :value) in parameterValues.entries)
           key: value.value,
       });

  /// Creates the configuration of [check] that no options file sets: each
  /// key of the check at its default.
  ProjectFileCheckConfiguration.byDefault(ProjectFileCheck check)
    : this(
        check: check,
        parameterValues: {
          for (final parameter in check.parameterSchema.parameters)
            parameter.name: ConfiguredValue(parameter.defaultValue, null),
        },
      );

  /// The project-file check.
  final ProjectFileCheck check;

  /// Every key of the check in effect by its name, `enabled` and `exclude`
  /// first, each with the file it came from.
  final Map<String, ConfiguredValue<Object>> parameterValues;

  /// The values of the keys in effect, as the check takes them.
  final RuleParameters parameters;

  /// Whether the check is on. It is on unless an options file switches it
  /// off.
  ConfiguredValue<bool> get enabled =>
      _valueOf(RuleParameterSchema.enabled, parameters.enabled);

  /// The path globs where the check places no result.
  ConfiguredValue<List<String>> get exclude =>
      _valueOf(RuleParameterSchema.exclude, parameters.exclude);

  ConfiguredValue<T> _valueOf<T extends Object>(
    RuleParameter<T> parameter,
    T value,
  ) => ConfiguredValue(value, parameterValues[parameter.name]?.file);
}
