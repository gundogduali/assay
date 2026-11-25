import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/config_text.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/project/project.dart';

/// `config`: prints the configuration in effect, which is the one both hosts
/// use, as a summary: the preset, the root options file, the version of the
/// program beside the version of `assay_lints` the project resolves, the
/// rules with their tier, the cross-file checks, the asset checks, the gate
/// conditions, the excluded paths, and every configuration error.
///
/// The summary says what a project chose and leaves out what it left alone:
/// a rule parameter, a key of a check or a key of the gate conditions is
/// printed only where its value is not the default, the cross-file checks,
/// the asset checks and the gate conditions only where the project changed
/// one of them, and a list of excluded paths is cut short. With `--verbose`
/// nothing is left out: every rule parameter, every key of a check and
/// every key of the gate conditions is printed with the options file its
/// value came from, a value laid over its default part by part, such as
/// the limits of `oversized_assets`, with each part and the file it came
/// from, every pattern of the excluded paths with the file that declares
/// it, and the file of the rule map.
///
/// It is the authoritative view of what assay judges with. The analyzer
/// still lists a rule as enabled that the project switched off under the
/// `assay:` key; this command does not.
///
/// On a configuration error it still prints what it can, with the value in
/// effect for the entry in error, and exits with the code of a configuration
/// error.
final class ConfigCommand extends AssayCommand {
  /// Creates the command.
  ConfigCommand(super.environment) {
    argParser.addFlag(
      _verboseFlag,
      negatable: false,
      help:
          'Print every rule parameter with the options file its value came '
          'from, every pattern of the excluded paths with the file that '
          'declares it, and the file of the rule map.',
    );
  }

  static const _verboseFlag = 'verbose';

  @override
  String get name => 'config';

  @override
  String get description =>
      'Prints the configuration in effect; with --verbose, the file each '
      'value came from.';

  @override
  Future<int> run() async {
    final arguments = argResults;
    if (arguments?.rest case [final first, ...]) {
      usageException('`$name` takes no argument, and was given `$first`.');
    }
    final project = Project(environment.workingDirectory);
    try {
      final configuration = project.readConfiguration(environment.rules);
      environment.out.write(
        PrintedConfiguration(
          configuration,
          project,
          environment.rules,
          versionAgreementWith(project),
          style,
          command: 'assay $name',
          verbose: arguments?.flag(_verboseFlag) ?? false,
        ),
      );
      return configuration.hasErrors
          ? ExitCodes.configurationOrUsageError
          : ExitCodes.pass;
    } finally {
      await project.dispose();
    }
  }
}
