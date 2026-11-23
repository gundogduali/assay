import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/call_facts.dart';
import 'package:assay_cli/src/cross_file/cross_file_analysis.dart';
import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/cross_file/declaration_fact.dart';
import 'package:assay_cli/src/cross_file/entry_points.dart';
import 'package:assay_cli/src/cross_file/file_facts.dart';
import 'package:assay_cli/src/cross_file/project_uses.dart';

/// `unnecessary_nullable`: a parameter declared with a nullable type, its
/// `?` written, to which every call in the project passes a value that
/// cannot be null.
///
/// The parameters are those of the functions, methods and constructors
/// whose calls the pass can count (see [CallFacts.parameters]). A call
/// from a test counts, and so does a call from generated code. A call
/// that leaves out an optional parameter passes its default value, which
/// may be null.
///
/// Errs towards silence: wherever the callers of a function cannot all be
/// seen, nothing of it is reported. Never reported is a parameter
///
/// - to which any call passes a value that may be null, the literal `null`
///   among them, or that any call leaves out where its default may be
///   null;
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
/// - of a method named `copyWith`, whose parameters are nullable so that
///   a call can leave out each value it keeps as it is, however every call
///   of the project happens to pass them;
/// - in a file that is not judged, that `unused_files` reports, or that
///   only a condition of an import or an export names.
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
  static String messageOf(ParameterFact parameter) {
    final function = parameter.function;
    return 'The parameter `${parameter.name}` of the ${function.kind.label} '
        '`${function.name}` is nullable, but every call in the project '
        'passes it a value that cannot be null.';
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
          for (final parameter in file.code.calls.parameters)
            if (seen.add(parameter.key) &&
                !_isOfCopyWith(parameter) &&
                calls.passOnlyValuesThatAreNotNull(parameter) &&
                !_mayBeCalledUnseen(parameter, file, uses))
              CrossFileFinding(
                path: file.path,
                range: parameter.range,
                message: messageOf(parameter),
                howToFix: howToFixOf(parameter),
              ),
    ];
  }

  /// Whether [parameter] is one of a method named `copyWith`.
  static bool _isOfCopyWith(ParameterFact parameter) =>
      parameter.function.kind == DeclarationKind.method &&
      parameter.function.simpleName == 'copyWith';

  /// Whether the function of [parameter], of [file], may be called from
  /// where the pass cannot see, or the parameter be filled so.
  static bool _mayBeCalledUnseen(
    ParameterFact parameter,
    FileFacts file,
    ProjectUses uses,
  ) {
    final function = parameter.function;
    if (parameter.isKeptAlive || uses.isReachedUnseen(function, file)) {
      return true;
    }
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
      _leftOut.addAll(calls.leftOut);
    }
  }

  final _called = <String>{};
  final _callersUnseen = <String>{};
  final _givenMaybeNull = <String>{};
  final _leftOut = <String>{};

  /// Whether the function of [parameter] is called, all its callers are
  /// seen, and every call passes the parameter a value that cannot be
  /// null: an argument, or the default value of a parameter it leaves out.
  bool passOnlyValuesThatAreNotNull(ParameterFact parameter) {
    final function = parameter.function.key;
    return _called.contains(function) &&
        !_callersUnseen.contains(function) &&
        !_givenMaybeNull.contains(parameter.key) &&
        (parameter.hasDefaultThatIsNotNull ||
            !_leftOut.contains(parameter.key));
  }
}
