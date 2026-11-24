import 'package:assay_cli/src/version.dart';

/// Whether the program and a project have the same version of assay.
///
/// The program is activated once for a machine and carries the rules of its
/// own version. The preset a project adopts comes from the `assay_lints`
/// package the project resolves, and that preset names the analyzer plugin
/// of the editor in exactly its own version: the three packages of assay
/// share one version number. When the program's version and the
/// project's differ, the editor and the command line can disagree about the
/// same file. The program then says so and judges all the same: the
/// difference changes no verdict and no exit code.
final class VersionAgreement {
  /// Creates the agreement between a program of the version [program] and a
  /// project that resolves the `assay_lints` package in the version [project],
  /// which is `null` for a project that has no such package or whose
  /// package states no version.
  const VersionAgreement({required this.project, this.program = assayVersion});

  /// The version of the program: the one of the `assay_cli` package, which
  /// asks for the `assay` package in exactly its own version.
  final String program;

  /// The version of the `assay_lints` package the project resolves, or `null`
  /// when that is not known.
  final String? project;

  /// Whether the two versions are known to differ.
  bool get differ => project != null && project != program;

  /// What follows from the difference and the command that removes it, or
  /// `null` when the versions do not differ.
  ///
  /// The command moves the program to the project's version: that one is
  /// held by the project's lockfile, for everyone who works on the project.
  String? get consequence => switch (project) {
    final project? when differ =>
      'so the editor and the command line can disagree. Run `dart pub '
          'global activate assay_cli $project` to bring them into line.',
    _ => null,
  };

  /// The one line the program warns with, or `null` when the versions do
  /// not differ.
  String? get warning {
    if ((project, consequence) case (final project?, final consequence?)) {
      return 'warning: this program is assay_cli $program and the project '
          'resolves assay_lints $project, $consequence';
    }
    return null;
  }
}
