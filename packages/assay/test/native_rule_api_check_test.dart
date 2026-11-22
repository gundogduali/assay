import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/import_check.dart';
import 'support/workspace.dart';

/// The Dart files of the library and of the programs of the package at
/// [root].
List<File> _sourceOf(String root) => [
  for (final part in const ['lib', 'bin'])
    if (Directory(p.join(root, part)).existsSync())
      ...Directory(p.join(root, part))
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => p.extension(file.path) == '.dart'),
];

void main() {
  group('the native-rule-API check', () {
    test("finds an import of the analyzer's rule-registration "
        'libraries', () {
      const source = '''
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart' as context;
export 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
''';

      expect(nativeRuleApiImports(source), [
        'package:analyzer/analysis_rule/analysis_rule.dart',
        'package:analyzer/analysis_rule/rule_context.dart',
        'package:analyzer/analysis_rule/rule_visitor_registry.dart',
      ]);
    });

    test('passes the syntax tree, the element model and the plugin '
        'libraries', () {
      const source = '''
import 'package:analysis_server_plugin/plugin.dart';
import 'package:analysis_server_plugin/registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/error/error.dart';
''';

      expect(nativeRuleApiImports(source), isEmpty);
    });
  });

  test("the analyzer's native rule-registration API is touched in the plugin "
      'adapter and nowhere else', () {
    final users = <String>{};
    for (final MapEntry(key: package, value: root)
        in workspacePackages().entries) {
      for (final file in _sourceOf(root)) {
        if (nativeRuleApiImports(file.readAsStringSync()).isNotEmpty) {
          final relative = p.split(p.relative(file.path, from: root));
          users.add('$package: ${p.posix.joinAll(relative)}');
        }
      }
    }

    expect(users, {'assay: lib/src/plugin/rule_adapter.dart'});
  });
}
