import 'package:assay/src/metrics/function_syntax.dart';

/// The parameter count of [function]: the number of parameters it declares,
/// positional and named, required and optional.
///
/// A getter has none. A type parameter is not a parameter, and the
/// parameters of a parameter that is itself a function are not counted.
int parameterCountOf(FunctionSyntax function) =>
    function.parameters?.parameters.length ?? 0;
