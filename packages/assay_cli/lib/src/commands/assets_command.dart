import 'package:assay_cli/src/assets/asset_checks.dart';
import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/engine/engine.dart';

/// `assets [checks…]`: runs the asset checks that exist, or the named
/// ones, on the assets that the package at the project root declares,
/// with the reporters of `check`.
///
/// The asset checks report and never judge, so the command exits with 0
/// whatever they find; their results enter neither the gate nor the
/// baseline. Only a configuration error, under which no check runs, or a
/// usage error ends it with another code, such as a name that is not one
/// of the checks; and a report file that cannot be written. A check that
/// fails while it runs is reported as failed, and the others run all the
/// same.
final class AssetsCommand extends AssayCommand {
  /// Creates the command.
  AssetsCommand(super.environment) {
    addReporterOption();
  }

  @override
  String get name => AssetChecks.command;

  @override
  String get description =>
      'Runs the asset checks on the assets the package declares.';

  @override
  String get invocation => '$programName $name [checks…]';

  @override
  Future<int> run() {
    final checks = AssetChecks(Engine(rules: environment.rules));
    return runNamedChecks(
      kind: 'asset check',
      names: checks.names,
      run: checks.run,
    );
  }
}
