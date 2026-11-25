import 'package:analyzer/dart/analysis/results.dart';
import 'package:assay_cli/src/cross_file/call_facts.dart';
import 'package:assay_cli/src/cross_file/code_walk.dart';
import 'package:assay_cli/src/cross_file/declaration_fact.dart';
import 'package:assay_cli/src/cross_file/element_keys.dart';
import 'package:assay_cli/src/cross_file/localization_facts.dart';
import 'package:assay_cli/src/cross_file/localization_notes.dart';
import 'package:assay_cli/src/cross_file/nullable_returns.dart';
import 'package:meta/meta.dart';

/// What the cross-file pass keeps of the code of one Dart file: what it
/// declares, what it refers to, and what keeps a declaration alive that
/// the file does not name.
///
/// Every declaration and every reference is known by its key (see
/// [keyOf]), which is the same in every file of the project.
@immutable
final class CodeFacts {
  /// Creates the facts of a file's code.
  const CodeFacts({
    this.declarations = const [],
    this.uses = const {},
    this.usesSeenBySdk = const {},
    this.namesWithoutElement = const {},
    this.enumsUsedWhole = const {},
    this.linkedMembers = const {},
    this.exports = const {},
    this.holdsEntryPointAnnotation = false,
    this.calls = const CallFacts(),
    this.localization = const LocalizationFacts(),
  });

  /// Collects the facts of the code of [resolved] in one walk over it.
  /// [isOfTheProject] says whether the file at an absolute path is a file
  /// of the project, which declarations of other packages are not.
  factory CodeFacts.of(
    ResolvedUnitResult resolved, {
    required bool Function(String path) isOfTheProject,
  }) {
    final walk = CodeWalk(
      resolved.lineInfo,
      resolved.typeSystem,
      isOfTheProject: isOfTheProject,
      isTranslationKeysOutput: isTranslationKeysOutput(resolved.unit),
    );
    resolved.unit.accept(walk);
    return CodeFacts(
      declarations: List.unmodifiable(walk.declarations),
      uses: walk.uses,
      usesSeenBySdk: walk.sdkUses.keys,
      namesWithoutElement: walk.namesWithoutElement,
      enumsUsedWhole: walk.enumsUsedWhole,
      linkedMembers: walk.linkedMembers,
      exports: resolved.isPart
          ? const {}
          : {
              for (final element
                  in resolved
                      .libraryElement
                      .exportNamespace
                      .definedNames2
                      .values)
                if (libraryPathOf(element) case final path?
                    when isOfTheProject(path))
                  ?keyOf(element)?.key,
            },
      holdsEntryPointAnnotation: walk.holdsEntryPointAnnotation,
      calls: isMarkedGenerated(resolved.unit)
          ? walk.calls.facts.withoutDeclarations
          : walk.calls.facts,
      localization: walk.localization.facts,
    );
  }

  /// The declarations of the file that the checks keep, in source order.
  final List<DeclarationFact> declarations;

  /// The keys of the declarations that the file refers to, each from
  /// outside the declaration itself: what a declaration refers to from
  /// inside its own body does not count. A reference to a member is a use
  /// of its type or extension as well, again from outside it.
  final Set<String> uses;

  /// The declarations that the analyzer's own count of uses, which its
  /// warnings of unused code rest on, counts as used by the file where
  /// [uses] does not hold them, each by its key as `sdkKeyOf` makes it (see
  /// `SdkUseNotes.keys`).
  final Set<String> usesSeenBySdk;

  /// The names that the file uses without the analyzer knowing what they
  /// name: a member called on a value of the type `dynamic`, a name that
  /// does not resolve in a file that does not compile, and the names of a
  /// symbol literal. Any declaration of such a name may be what is meant.
  final Set<String> namesWithoutElement;

  /// The keys of the enums that the file uses as a whole: through their
  /// `values`, or by a switch over a value of the enum's type. Every value
  /// of such an enum may be reached without being named.
  final Set<String> enumsUsedWhole;

  /// The keys of the members of the project that the types of the file
  /// link to another declaration of the same name in their hierarchy: a
  /// member that overrides or implements another, that is overridden or
  /// implemented, or that a type inherits in place of a member of an
  /// interface it implements. Any of them may be called through another.
  final Set<String> linkedMembers;

  /// The keys of the declarations of the project that the file exports as
  /// a library, its own public declarations among them; empty for a part.
  final Set<String> exports;

  /// Whether a declaration of the file carries the annotation that keeps it
  /// for the Dart VM, `@pragma('vm:entry-point')`.
  final bool holdsEntryPointAnnotation;

  /// The parameters the file declares nullable or optional, its return
  /// types that give no null, and what its calls pass. A file that says it
  /// was generated declares none of the first two: what a generator
  /// writes is not the project's to change.
  final CallFacts calls;

  /// The localization classes, strings and setups of easy_localization
  /// that the file holds.
  final LocalizationFacts localization;
}
