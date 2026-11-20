/// The checks on what assay's source imports: that it stays on the
/// analyzer's public API, and that the analyzer's native rule-registration API
/// stays in one place.
library;

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';

/// The addresses that the Dart source [source] imports, exports or includes
/// as a part and that are internal libraries of another package.
///
/// Internal are the libraries under another package's `src` directory, and
/// every library of a package whose name starts with an underscore.
/// [ownPackage] is the package [source] belongs to; its own `src` libraries
/// are its own business.
List<String> internalImports(String source, {required String ownPackage}) => [
  for (final address in importedAddresses(source))
    if (_isInternal(address, ownPackage)) address,
];

/// The addresses that the Dart source [source] imports, exports or includes
/// as a part that belong to the analyzer's native rule-registration API: the
/// libraries a native analyzer rule is declared and registered with.
///
/// That API is being replaced, so assay keeps it to one library.
List<String> nativeRuleApiImports(String source) => [
  for (final address in importedAddresses(source))
    if (address.startsWith('package:analyzer/analysis_rule/')) address,
];

/// Every address that the Dart source [source] imports, exports or includes
/// as a part.
List<String> importedAddresses(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  return [
    for (final directive in unit.directives.whereType<UriBasedDirective>())
      ..._addressesOf(directive),
  ];
}

Iterable<String> _addressesOf(UriBasedDirective directive) => [
  ?directive.uri.stringValue,
  if (directive is NamespaceDirective)
    for (final configuration in directive.configurations)
      ?configuration.uri.stringValue,
];

bool _isInternal(String address, String ownPackage) {
  final uri = Uri.tryParse(address);
  if (uri == null || uri.scheme != 'package') return false;
  final segments = uri.pathSegments;
  if (segments.isEmpty) return false;
  final package = segments.first;
  if (package.startsWith('_')) return true;
  return package != ownPackage && segments.length > 1 && segments[1] == 'src';
}
