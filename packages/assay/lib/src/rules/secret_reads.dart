/// What the rules of security take for a read of a secret: a text, or the
/// bytes of one, that code reads by a credential name.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rules/credential_names.dart';
import 'package:assay/src/rules/in_function_flow.dart';
import 'package:assay/src/rules/package_members.dart';
import 'package:assay/src/rules/variable_values.dart';

/// What [expression] reads, in words for a message (`a token`), where it
/// reads a secret by its name: a variable, a parameter, a field or a
/// getter whose name is a credential name ([credentialKindOf]), read by
/// its name, its prefixed name or a property access, whose static type is
/// `String`, or bytes as well where [orBytes] says so (`List<int>`,
/// `Uint8List`). `null` for any other expression.
///
/// A value of another type is no secret by its name, whatever it is called:
/// a token of a parser, or the token that cancels a request. A constant is
/// none either: its value is a literal in the source, the name of a key of
/// the preferences more often than not, and a secret written there is the
/// matter of hard-coded credentials.
String? secretReadKindOf(Expression expression, {bool orBytes = false}) {
  final name = switch (expression) {
    SimpleIdentifier(:final name) => name,
    PrefixedIdentifier(:final identifier) => identifier.name,
    PropertyAccess(:final propertyName) => propertyName.name,
    _ => null,
  };
  if (name == null || !_isSecretType(expression.staticType, orBytes)) {
    return null;
  }
  if (variableReadBy(expression)?.isConst ?? false) return null;
  return credentialKindOf(name);
}

/// The in-function flow from a text read by a credential name, as
/// [secretReadKindOf] reads one.
const fromSecretText = InFunctionFlow(_readsSecretText);

/// What the secret is that [expression] is made from by [fromSecretText],
/// in words for a message, or `null` where it is made from none.
String? secretTextKindIn(Expression expression) =>
    switch (fromSecretText.sourceOf(expression)) {
      final source? => secretReadKindOf(source),
      null => null,
    };

bool _readsSecretText(Expression expression) =>
    secretReadKindOf(expression) != null;

const _bytes = KnownClass('dart:typed_data', 'Uint8List');

/// Whether a value of [type] is a text, or bytes where [orBytes] says so.
bool _isSecretType(DartType? type, bool orBytes) {
  if (type is! InterfaceType) return false;
  if (type.isDartCoreString) return true;
  if (!orBytes) return false;
  return _bytes.isIt(type.element) ||
      (type.isDartCoreList && type.typeArguments.single.isDartCoreInt);
}
