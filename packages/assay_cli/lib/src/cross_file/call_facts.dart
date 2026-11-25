import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/declaration_fact.dart';
import 'package:meta/meta.dart';

/// A parameter of a function, a method or a constructor of the project
/// that is declared with a nullable type, written with its `?`, or that is
/// optional, as the cross-file pass keeps it.
@immutable
final class ParameterFact {
  /// Creates the parameter known by [key], named [name], of [function],
  /// whose name stands at [range].
  const ParameterFact({
    required this.key,
    required this.name,
    required this.function,
    required this.range,
    this.isWrittenNullable = true,
    this.isOptional = false,
    this.hasDefaultThatIsNotNull = false,
    this.hasDefault = false,
    this.isLeftOutByConvention = false,
    this.isKeptAlive = false,
  });

  /// The key by which every file of the project knows the parameter: the
  /// key of its function with its position, or for a named parameter its
  /// name.
  final String key;

  /// The parameter's name.
  final String name;

  /// The function, method or constructor the parameter belongs to.
  final DeclarationFact function;

  /// Where the parameter's name stands in its file.
  final ViolationRange range;

  /// Whether the parameter is declared with a nullable type, written with
  /// its `?`.
  final bool isWrittenNullable;

  /// Whether the parameter is optional, positional or named.
  final bool isOptional;

  /// Whether the parameter has a default value written.
  final bool hasDefault;

  /// Whether a call leaves the parameter out by convention, whatever the
  /// parameter is for: a super parameter, which hands on a parameter of the
  /// superclass's constructor, and a key of a Flutter widget, which a
  /// widget's constructor takes whether a call passes one or not.
  final bool isLeftOutByConvention;

  /// Whether the parameter is optional with a default value that cannot be
  /// null, which a call that leaves the parameter out passes.
  final bool hasDefaultThatIsNotNull;

  /// Whether an annotation of code generation or of a framework is
  /// written on the parameter itself (see `keepsAlive`).
  final bool isKeptAlive;
}

/// A function or a method of the project whose return type is written
/// nullable, with its `?`, while each way out of its body gives a value
/// that cannot be null, as the cross-file pass keeps it.
@immutable
final class ReturnFact {
  /// Creates the return type at [range] of [function].
  const ReturnFact({required this.function, required this.range});

  /// The function or the method.
  final DeclarationFact function;

  /// Where the return type stands in its file.
  final ViolationRange range;
}

/// What the cross-file pass keeps of the calls of one Dart file: the
/// parameters it declares nullable or optional, the return types it
/// declares nullable that give no null, and what its calls pass to the
/// functions, methods and constructors of the project.
///
/// A function is known by its key, a parameter by the key of
/// [ParameterFact.key]; both are the same in every file of the project.
@immutable
final class CallFacts {
  /// Creates the facts of a file's calls.
  const CallFacts({
    this.parameters = const [],
    this.called = const {},
    this.callersUnseen = const {},
    this.givenMaybeNull = const {},
    this.givenNull = const {},
    this.givenOtherThanNull = const {},
    this.leftOut = const {},
    this.returns = const [],
  });

  /// The parameters of the file declared with a nullable type or optional,
  /// in source order: of the functions, methods and constructors whose
  /// calls the pass can count, which an operator, a setter, and a
  /// declaration that is abstract or external are not.
  final List<ParameterFact> parameters;

  /// The functions and methods of the file, of those whose calls the pass
  /// can count, whose return type is written nullable while no way out of
  /// their body gives null, in source order.
  final List<ReturnFact> returns;

  /// The keys of the functions, methods and constructors that the file
  /// calls from outside themselves.
  final Set<String> called;

  /// The keys of the functions, methods and constructors whose callers the
  /// file hides: one it uses as a value (a tear-off, a callback), one a
  /// constructor redirects to, and a constructor of a superclass that a
  /// constructor no code declares calls.
  final Set<String> callersUnseen;

  /// The keys of the parameters to which a call of the file passes a value
  /// that may be null, the literal `null` among them.
  final Set<String> givenMaybeNull;

  /// The keys of the parameters to which a call of the file passes the
  /// literal `null`.
  final Set<String> givenNull;

  /// The keys of the parameters to which a call of the file passes
  /// anything but the literal `null`.
  final Set<String> givenOtherThanNull;

  /// The keys of the parameters that a call of the file leaves out.
  final Set<String> leftOut;

  /// These facts with no parameter and no return type of the file's own:
  /// only what its calls pass.
  CallFacts get withoutDeclarations => CallFacts(
    called: called,
    callersUnseen: callersUnseen,
    givenMaybeNull: givenMaybeNull,
    givenNull: givenNull,
    givenOtherThanNull: givenOtherThanNull,
    leftOut: leftOut,
  );
}
