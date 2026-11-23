import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

void main() {
  group('the wrapper that offers a fix in the editor', () {
    test("offers any rule's fix at the rule's violation, under the rule's "
        'description of it, with no code of the rule for the '
        'editor', () async {
      await inAnalyzerHost(const _RenamesTarget(_rename), (host) async {
        final fix = await host.fixAt('''
void keep() {}
void target() {}
''');

        expect(fix?.message, 'Rename the function');
        expect(fix?.id, 'assay.fix.renames_target');
        expect(fix?.text, '''
void keep() {}
void renamed() {}
''');
      });
    });

    test('offers nothing where the fix writes no edit', () async {
      await inAnalyzerHost(const _RenamesTarget(_writeNothing), (host) async {
        expect(await host.fixAt('void target() {}\n'), isNull);
      });
    });

    test('offers nothing where the fix is not available for the violation, '
        'and does not ask it for edits there', () async {
      await inAnalyzerHost(
        const _RenamesTarget(_throwHalfWay, isAvailableAt: _nowhere),
        (host) async {
          expect(await host.fixAt('void target() {}\n'), isNull);
        },
      );
    });

    test('offers nothing, and nothing written before, where the fix '
        'throws', () async {
      await inAnalyzerHost(const _RenamesTarget(_throwHalfWay), (host) async {
        expect(await host.fixAt('void target() {}\n'), isNull);
      });
    });
  });
}

void _rename(FixSite site, DartFileEditBuilder builder) =>
    builder.addSimpleReplacement(_nameAt(site), 'renamed');

void _writeNothing(FixSite site, DartFileEditBuilder builder) {}

bool _everywhere(FixSite site) => true;

bool _nowhere(FixSite site) => false;

void _throwHalfWay(FixSite site, DartFileEditBuilder builder) {
  _rename(site, builder);
  throw StateError('A defect of the fix.');
}

/// Where the name of the function at [site] stands.
SourceRange _nameAt(FixSite site) {
  final function = site.unit.unit.declarations
      .whereType<FunctionDeclaration>()
      .firstWhere((declaration) => declaration.offset == site.offset);
  return SourceRange(function.name.offset, function.name.length);
}

/// An advisory test rule that reports every top-level function named
/// `target`, with the fix that [_write] writes, available where
/// [_isAvailableAt] says.
final class _RenamesTarget extends Rule {
  const _RenamesTarget(
    this._write, {
    FixAvailability isAvailableAt = _everywhere,
  }) : _isAvailableAt = isAvailableAt;

  final FixWriter _write;
  final FixAvailability _isAvailableAt;

  @override
  String get name => 'renames_target';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A function is named target.';

  @override
  String get howToFix => 'Rename the function.';

  @override
  RuleFix get fix => RuleFix(
    description: 'Rename the function',
    write: _write,
    isAvailableAt: _isAvailableAt,
  );

  @override
  List<Violation> violationsIn(
    ResolvedUnit unit,
    RuleParameters parameters,
  ) => [
    for (final declaration
        in unit.unit.declarations.whereType<FunctionDeclaration>())
      if (declaration.name.lexeme == 'target') violationAt(unit, declaration),
  ];
}
