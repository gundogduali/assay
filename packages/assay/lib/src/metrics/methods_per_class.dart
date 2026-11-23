import 'package:analyzer/dart/ast/ast.dart';
import 'package:assay/src/metrics/class_syntax.dart';

/// The methods per class of [declaration]: the number of methods it
/// declares.
///
/// A method is one of its members that is a method or an operator, an
/// instance member or a static one, with a body or abstract. A constructor
/// is not a method, and neither are a getter and a setter, which belong to
/// a property as a field does. A field is not counted, nor a function that
/// a method declares inside its body.
///
/// No rule limits this metric: it is reported only.
int methodsPerClassOf(ClassSyntax declaration) => declaration.members
    .whereType<MethodDeclaration>()
    .where((method) => !method.isGetter && !method.isSetter)
    .length;
