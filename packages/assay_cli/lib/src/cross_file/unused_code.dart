import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/cross_file_analysis.dart';
import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/cross_file/declaration_fact.dart';
import 'package:assay_cli/src/cross_file/entry_points.dart';
import 'package:assay_cli/src/cross_file/project_uses.dart';
import 'package:assay_cli/src/cross_file/sdk_unused_code.dart';

/// `unused_code`: a declaration that nothing in the project refers to.
///
/// The declarations are those the pass keeps (see [DeclarationKind]): the
/// types, extensions, type aliases, functions and variables of the top
/// level, and the members of a type or an extension. A use from a test
/// counts, and so does a use from generated code; what a declaration
/// refers to from inside itself does not.
///
/// Errs towards silence. Never reported:
///
/// - an entry point: a top-level `main`, `testExecutable` of
///   `flutter_test_config.dart`, `plugin` of `lib/main.dart`;
/// - a declaration that an annotation keeps alive, and every member of a
///   type it keeps, and a constructor that is there to keep a class from
///   being made (see [DeclarationFact.isKeptAlive]);
/// - a member that overrides or implements another, or is overridden or
///   implemented, or that stands in for a member of an interface;
/// - a member named like a member of `Object`, `call`, `toJson` and
///   `fromJson`, which code that is not in the project calls by name;
/// - a declaration whose name is used without an element anywhere in the
///   project: on a value of the type `dynamic`, in a file that does not
///   compile, in a symbol literal;
/// - a value of an enum that is used as a whole;
/// - in a package that has a public API, what its public libraries
///   export, what a library of its `lib/src/` exports of other libraries,
///   and a public member of a public type;
/// - a declaration in a file that is not judged, in a file that
///   `unused_files` reports, in a file that only a condition of an import
///   or an export names (what the project uses goes to the file the
///   analyzer resolves the import to, and the file of the condition
///   stands in for it on another platform), and a member of a type or an
///   extension that is reported itself;
/// - a declaration that a warning of the analyzer reports at its name,
///   `unused_element` or `unused_field`, where the SDK that runs reports it
///   and the configuration does not ignore the warning under
///   `analyzer.errors`: a private one of the top level, a member that
///   cannot be reached from outside its library, and such a constructor
///   with a name beside another (see [SdkUnusedCode]), unless the
///   analyzer counts a use of it that the pass does not
///   (see [SdkUseNotes.keys]). The place is the SDK's.
final class UnusedCode implements CrossFileAnalysis {
  /// Creates the check.
  const UnusedCode();

  /// How to fix a result of the check.
  static const howToFix = 'Delete the declaration if nothing needs it.';

  /// What a result of the check says of [declaration].
  static String messageOf(DeclarationFact declaration) =>
      'Nothing in the project refers to the ${declaration.kind.label} '
      '`${declaration.name}`.';

  @override
  CrossFileCheck get check => CrossFileCheck.unusedCode;

  @override
  List<CrossFileFinding> findingsIn(ProjectFacts project) {
    final uses = ProjectUses(project);
    final reached = reachedFiles(project);
    final seen = <String>{};
    return [
      for (final file in project.files)
        if (file.isJudged && reached.contains(file.path))
          for (final declaration in file.code.declarations)
            if (seen.add(declaration.key) && uses.isUnused(declaration, file))
              CrossFileFinding(
                path: file.path,
                range: declaration.range,
                message: messageOf(declaration),
                howToFix: howToFix,
                reportedBySdk: uses.sdkDiagnosticOf(declaration),
              ),
    ];
  }
}
