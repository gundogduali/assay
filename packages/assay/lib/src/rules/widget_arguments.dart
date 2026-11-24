/// What the rules of Flutter scope ask about the arguments of a widget
/// constructor call: which one has a given name, and whether one gives a
/// value at all.
library;

import 'package:analyzer/dart/ast/ast.dart';

/// The argument named [name] of [arguments], or `null` when there is none.
NamedArgument? namedArgumentOf(ArgumentList arguments, String name) {
  for (final argument in arguments.arguments) {
    if (argument is NamedArgument && argument.name.lexeme == name) {
      return argument;
    }
  }
  return null;
}

/// The names of the named arguments of [arguments] whose value is not the
/// literal `null`, in source order: those that give a value. An argument
/// that is `null` written out gives none.
Iterable<String> givenArgumentNames(ArgumentList arguments) => [
  for (final argument in arguments.arguments)
    if (argument is NamedArgument &&
        argument.argumentExpression.unParenthesized is! NullLiteral)
      argument.name.lexeme,
];
