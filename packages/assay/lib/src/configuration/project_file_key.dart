import 'package:assay/src/configuration/closest_name.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/configuration_error.dart';
import 'package:assay/src/configuration/project_file_check.dart';
import 'package:assay/src/configuration/read_errors.dart';
import 'package:assay/src/configuration/written_values.dart';
import 'package:assay/src/configuration/yaml_content.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:yaml/yaml.dart';

/// What the files of one read set under `assay.project_files`: the
/// configuration of each project-file check.
///
/// Each file is applied key by key over what the files before it set. An
/// entry in error is reported and not applied. A value written takes the
/// place of the one before it as a whole: no key of a project-file check is
/// laid over the one before it part by part.
final class ProjectFileKey {
  /// Creates the reading of the `assay.project_files` keys of a project;
  /// what is wrong goes to [_errors].
  ProjectFileKey(this._errors);

  final ReadErrors _errors;

  /// What the files set for the project-file checks, by check and then by
  /// the name of the key. An entry in error is never among them.
  final Map<ProjectFileCheck, Map<String, ConfiguredValue<Object>>> _set = {};

  /// The configuration of every project-file check, in the order of the
  /// checks: each key of a check as a file sets it, or its default.
  List<ProjectFileCheckConfiguration> get checks => List.unmodifiable([
    for (final check in ProjectFileCheck.values)
      ProjectFileCheckConfiguration(
        check: check,
        parameterValues: {
          for (final parameter in check.parameterSchema.parameters)
            parameter.name:
                _set[check]?[parameter.name] ??
                ConfiguredValue(parameter.defaultValue, null),
        },
      ),
  ]);

  /// Applies [checks], the `assay.project_files` key of [file], over what
  /// the files before it set.
  void apply(Uri file, YamlNode checks) {
    final section = _errors.mapAt(file, _key, checks);
    if (section == null) return;
    for (final (name, value) in entriesOf(section)) {
      final check = ProjectFileCheck.named(name);
      if (check == null) {
        _errors.report(
          ConfigurationErrorKind.unknownProjectFileCheck,
          file,
          '$_key.$name',
          noProjectFileCheckNamed(name),
        );
      } else if (value case YamlScalar(value: final bool enabled)) {
        _keep(check, RuleParameterSchema.enabled.name, enabled, file);
      } else if (_errors.entryAt(file, '$_key.$name', value) case final keys?) {
        for (final (key, written) in entriesOf(keys)) {
          _applyKey(file, check, key, written);
        }
      }
    }
  }

  /// The key the checks are written under.
  static const _key = 'assay.project_files';

  void _applyKey(Uri file, ProjectFileCheck check, String key, YamlNode raw) {
    final where = '$_key.${check.key}.$key';
    final parameter = check.parameterSchema.find(key);
    if (parameter == null) {
      _errors.report(
        ConfigurationErrorKind.unknownKey,
        file,
        where,
        _noKeyNamed(key, of: check),
      );
      return;
    }
    if (_errors.valueAt(file, where, raw, parameter) case final written?) {
      (_set[check] ??= {})[parameter.name] = written;
    }
  }

  void _keep(ProjectFileCheck check, String key, Object value, Uri file) =>
      (_set[check] ??= {})[key] = ConfiguredValue(value, file);

  /// What is said of [key], which none of the keys of the check [of] is:
  /// with the keys of the check. A check that has only the keys every
  /// check has is not named, since its keys are those of any check.
  static String _noKeyNamed(String key, {required ProjectFileCheck of}) {
    final schema = of.parameterSchema;
    final names = [for (final known in schema.parameters) '`${known.name}`'];
    final head = schema.own.isEmpty
        ? 'A project-file check'
        : 'The project-file check `${of.key}`';
    final last = names.removeLast();
    return '$head has no key `$key`. Its keys are ${names.join(', ')} and '
        '$last.';
  }
}
