/// The check that keeps assay on the analyzer's public API.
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
List<String> internalImports(String source, {required String ownPackage}) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  return [
    for (final directive in unit.directives.whereType<UriBasedDirective>())
      for (final address in _addressesOf(directive))
        if (_isInternal(address, ownPackage)) address,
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
