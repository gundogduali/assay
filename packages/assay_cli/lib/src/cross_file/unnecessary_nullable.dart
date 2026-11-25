import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/call_facts.dart';
import 'package:assay_cli/src/cross_file/cross_file_analysis.dart';
import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/cross_file/declaration_fact.dart';
import 'package:assay_cli/src/cross_file/entry_points.dart';
import 'package:assay_cli/src/cross_file/file_facts.dart';
import 'package:assay_cli/src/cross_file/nullable_returns.dart';
import 'package:assay_cli/src/cross_file/project_uses.dart';

/// `unnecessary_nullable`: a declaration whose `?`, or whose optional
/// parameter, the calls of the whole project show to be of no use. Four
/// cases, each with a message of its own:
///
/// - a parameter declared with a nullable type, its `?` written, to which
///   every call passes a value that cannot be null;
/// - a parameter declared nullable to which every call passes the literal
///   `null`, or leaves out where it has no default: it is always null, and
///   the code that handles a value for it never runs;
/// - an optional parameter that every call leaves out: it always holds its
///   default value, or null;
/// - a function or a method whose return type is written nullable while
///   no way out of its body gives null (see [nonNullReturnTypeOf]), so
///   that every caller tests for a null that never comes.
///
/// The parameters are those of the functions, methods and constructors
/// whose calls the pass can count (see [CallFacts.parameters]). A call
/// from a test counts, and so does a call from generated code. A call
/// that leaves out an optional parameter passes its default value, which
/// may be null.
///
/// Errs towards silence: wherever the callers of a function cannot all be
/// seen, nothing of it is reported. Never reported is a declaration
///
/// - to which a call passes what the case does not say: a parameter to
///   which any call passes a value that may be null, or that any call
///   leaves out where its default may be null, for the first case; a
///   value other than null, for the second; anything, for the third;
/// - of a function that nothing in the project calls from outside itself,
///   which is `unused_code`'s matter;
/// - of a function used as a value anywhere (a tear-off, a callback), of
///   a constructor that another redirects to, and of a constructor that a
///   constructor which no code declares calls (see
///   [CallFacts.callersUnseen]);
/// - of a declaration that may be reached from where the pass cannot see,
///   by the rules of `unused_code` (see [ProjectUses.isReachedUnseen]): an
///   override and what it overrides or stands in for, an entry point, a
///   declaration that an annotation keeps alive, with every member of a
///   type it keeps, a member called by its name from outside the project,
///   a declaration whose name is used without an element, and the public
///   API of a package that has one;
/// - that carries an annotation of code generation or of a framework;
/// - of a method named `copyWith`, whose parameters are nullable and
///   optional so that a call can leave out each value it keeps as it is,
///   however every call of the project happens to pass them;
/// - a super parameter or the key of a Flutter widget, for the second and
///   the third case: a constructor takes them by convention;
/// - in a file that a generator wrote, as a comment before its first token
///   says (see [isMarkedGenerated]); its calls count all the same;
/// - in a file that is not judged, that `unused_files` reports, or that
///   only a condition of an import or an export names.
///
/// A parameter is reported for one case at most: that it is never passed
/// before that it is always null, and that before the first case.
final class UnnecessaryNullable implements CrossFileAnalysis {
  /// Creates the check.
  const UnnecessaryNullable();

  /// How to fix a result of the check at [parameter]: an optional
  /// parameter whose default may be null becomes required as well, for
  /// no call leaves it out.
  static String howToFixOf(ParameterFact parameter) =>
      parameter.isOptional && !parameter.hasDefaultThatIsNotNull
      ? 'Make the parameter required and non-nullable if no caller needs to '
            'pass null.'
      : 'Make the parameter non-nullable if no caller needs to pass null.';

  /// What a result of the check says of [parameter].
  static String messageOf(ParameterFact parameter) =>
      'The parameter ${_named(parameter)} is nullable, but every call in the '
      'project passes it a value that cannot be null.';

  /// What a result of the check says of [parameter], which every call
  /// passes null.
  static String alwaysNullMessageOf(ParameterFact parameter) =>
      'The parameter ${_named(parameter)} is always null: every call in the '
      'project passes it null.';

  /// How to fix a result at a parameter that every call passes null.
  static const alwaysNullHowToFix =
      'Remove the parameter and the code for a value of it, unless a caller '
      'is meant to pass one.';

  /// What a result of the check says of [parameter], which no call passes.
  static String neverPassedMessageOf(ParameterFact parameter) =>
      'The optional parameter ${_named(parameter)} is never passed: every '
      'call in the project leaves it out.';

  /// How to fix a result at [parameter], which no call passes.
  static String neverPassedHowToFixOf(ParameterFact parameter) =>
      parameter.hasDefault
      ? 'Remove the parameter and use its default value where it is read, '
            'unless a caller is meant to pass it.'
      : 'Remove the parameter, which is always null, and the code for a '
            'value of it, unless a caller is meant to pass it.';

  /// What a result of the check says of the return type of [function].
  static String returnMessageOf(DeclarationFact function) =>
      'The return type of the ${function.kind.label} `${function.name}` is '
      'nullable, but no way out of it gives null.';

  /// How to fix a result at a return type that gives no null.
  static const returnHowToFix =
      'Make the return type non-nullable if no caller needs to test for '
      'null.';

  static String _named(ParameterFact parameter) {
    final function = parameter.function;
    return '`${parameter.name}` of the ${function.kind.label} '
        '`${function.name}`';
  }

  @override
  CrossFileCheck get check => CrossFileCheck.unnecessaryNullable;

  @override
  List<CrossFileFinding> findingsIn(ProjectFacts project) {
    final calls = _ProjectCalls(project);
    final uses = ProjectUses(project);
    final reached = reachedFiles(project);
    final seen = <String>{};
    return [
      for (final file in project.files)
        if (file.isJudged &&
            reached.contains(file.path) &&
            !uses.isBranch(file))
          ..._findingsOf(file, calls, uses, seen),
    ];
  }

  /// The results in [file], leaving out the declarations whose keys [seen]
  /// holds already and adding the keys of those it judges.
  static Iterable<CrossFileFinding> _findingsOf(
    FileFacts file,
    _ProjectCalls calls,
    ProjectUses uses,
    Set<String> seen,
  ) => [
    for (final parameter in file.code.calls.parameters)
      if (seen.add(parameter.key) &&
          _mayBeJudged(parameter.function, file, uses) &&
          !parameter.isKeptAlive)
        ?_findingAt(parameter, file, calls),
    for (final returned in file.code.calls.returns)
      if (seen.add(returned.function.key) &&
          _mayBeJudged(returned.function, file, uses) &&
          calls.isCalledBySeenCallers(returned.function.key))
        CrossFileFinding(
          path: file.path,
          range: returned.range,
          message: returnMessageOf(returned.function),
          howToFix: returnHowToFix,
        ),
  ];

  /// Whether what [function], of [file], declares may be judged: it is no
  /// `copyWith`, and nothing calls it from where the pass cannot see.
  static bool _mayBeJudged(
    DeclarationFact function,
    FileFacts file,
    ProjectUses uses,
  ) => !_isOfCopyWith(function) && !_mayBeCalledUnseen(function, file, uses);

  /// The result at [parameter], of [file], of the first case it is one
  /// of, or `null` where it is none.
  static CrossFileFinding? _findingAt(
    ParameterFact parameter,
    FileFacts file,
    _ProjectCalls calls,
  ) {
    final (message, howToFix) = switch (parameter) {
      _ when calls.passNothing(parameter) => (
        neverPassedMessageOf(parameter),
        neverPassedHowToFixOf(parameter),
      ),
      _ when calls.passOnlyNull(parameter) => (
        alwaysNullMessageOf(parameter),
        alwaysNullHowToFix,
      ),
      ParameterFact(isWrittenNullable: true)
          when calls.passOnlyValuesThatAreNotNull(parameter) =>
        (messageOf(parameter), howToFixOf(parameter)),
      _ => (null, null),
    };
    if (message == null || howToFix == null) return null;
    return CrossFileFinding(
      path: file.path,
      range: parameter.range,
      message: message,
      howToFix: howToFix,
    );
  }

  /// Whether [function] is a method named `copyWith`.
  static bool _isOfCopyWith(DeclarationFact function) =>
      function.kind == DeclarationKind.method &&
      function.simpleName == 'copyWith';

  /// Whether [function], of [file], may be called from where the pass
  /// cannot see.
  static bool _mayBeCalledUnseen(
    DeclarationFact function,
    FileFacts file,
    ProjectUses uses,
  ) {
    if (uses.isReachedUnseen(function, file)) return true;
    if (function.kind != DeclarationKind.constructor) return false;
    final type = uses.declarationOf(function.container);
    return type != null && uses.isNamedWithoutElement(type.simpleName);
  }
}

/// What the calls of the whole project pass, as the check asks it of one
/// parameter.
final class _ProjectCalls {
  _ProjectCalls(ProjectFacts project) {
    for (final file in project.files) {
      final calls = file.code.calls;
      _called.addAll(calls.called);
      _callersUnseen.addAll(calls.callersUnseen);
      _givenMaybeNull.addAll(calls.givenMaybeNull);
      _givenNull.addAll(calls.givenNull);
      _givenOtherThanNull.addAll(calls.givenOtherThanNull);
      _leftOut.addAll(calls.leftOut);
    }
  }

  final _called = <String>{};
  final _callersUnseen = <String>{};
  final _givenMaybeNull = <String>{};
  final _givenNull = <String>{};
  final _givenOtherThanNull = <String>{};
  final _leftOut = <String>{};

  /// Whether the function known by [function] is called and all its
  /// callers are seen.
  bool isCalledBySeenCallers(String function) =>
      _called.contains(function) && !_callersUnseen.contains(function);

  /// Whether the function of [parameter] is called, all its callers are
  /// seen, and every call passes the parameter a value that cannot be
  /// null: an argument, or the default value of a parameter it leaves out.
  bool passOnlyValuesThatAreNotNull(ParameterFact parameter) =>
      isCalledBySeenCallers(parameter.function.key) &&
      !_givenMaybeNull.contains(parameter.key) &&
      (parameter.hasDefaultThatIsNotNull || !_leftOut.contains(parameter.key));

  /// Whether [parameter] is declared nullable, its function is called, all
  /// its callers are seen, and every call passes it the literal `null` or
  /// leaves it out where it has no default, at least one of them passing
  /// `null`.
  bool passOnlyNull(ParameterFact parameter) =>
      parameter.isWrittenNullable &&
      !parameter.isLeftOutByConvention &&
      isCalledBySeenCallers(parameter.function.key) &&
      _givenNull.contains(parameter.key) &&
      !_givenOtherThanNull.contains(parameter.key) &&
      !(parameter.hasDefault && _leftOut.contains(parameter.key));

  /// Whether [parameter] is optional, its function is called, all its
  /// callers are seen, and every call leaves it out.
  bool passNothing(ParameterFact parameter) =>
      parameter.isOptional &&
      !parameter.isLeftOutByConvention &&
      isCalledBySeenCallers(parameter.function.key) &&
      !_givenNull.contains(parameter.key) &&
      !_givenOtherThanNull.contains(parameter.key);
}
