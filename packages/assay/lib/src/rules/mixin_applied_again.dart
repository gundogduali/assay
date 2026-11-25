import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/list_item_deletion.dart';

/// Reports a mixin in a `with` clause that is applied already below it,
/// with the same type arguments, where applying it again changes nothing:
/// `class Panel extends Base with Logging {}` where `Base` applies
/// `Logging` itself, or `with Logging, Logging`.
///
/// Applying a mixin again is not always without effect: its members are
/// put on top once more, over whatever overrode them in between. So it is
/// reported only where nothing between the two applications declares a
/// member of the name of a member of the mixin: no class of the chain of
/// superclasses up to the one that applied it first, that class
/// included, and no other mixin applied in between. Nor is it reported
/// where the mixin declares an instance field with an initializer, which
/// would run again for the second copy of the field. A mixin that a
/// superclass only implements is not applied by it.
///
/// A violation covers the mixin in the clause. Its fix deletes it, with
/// the `with` where it is the only mixin of a class or an enum, and where
/// no comment stands in what it deletes.
final class MixinAppliedAgain extends Rule {
  /// Creates the rule.
  const MixinAppliedAgain();

  @override
  String get name => 'mixin_applied_again';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This mixin is applied already below this class, and nothing between '
      'overrides it, so applying it again changes nothing.';

  @override
  String get howToFix => 'Delete the mixin from the with clause.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the mixin',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final mixins = <NamedType>[];
    unit.unit.accept(_RepeatedMixins(mixins));
    return [for (final mixin in mixins) violationAt(unit, mixin)];
  }
}

/// Collects each mixin of a `with` clause that is applied again without
/// effect.
final class _RepeatedMixins extends RecursiveAstVisitor<void> {
  _RepeatedMixins(this._mixins);

  final List<NamedType> _mixins;

  @override
  void visitWithClause(WithClause node) {
    _mixins.addAll(repeatedMixinsOf(node));
    super.visitWithClause(node);
  }
}

/// The mixins of [clause] that are applied again without effect.
List<NamedType> repeatedMixinsOf(WithClause clause) {
  final owner = _ownerOf(clause.parent);
  if (owner == null) return const [];
  final types = clause.mixinTypes;
  return [
    for (final (index, mixin) in types.indexed)
      if (mixin.type case final InterfaceType type
          when _isAppliedBelow(type, _layersBelow(owner, types, index)))
        mixin,
  ];
}

/// The class or the enum that declares the `with` clause [declaration]
/// holds, or `null` where it is anything else.
InterfaceElement? _ownerOf(AstNode? declaration) => switch (declaration) {
  ClassDeclaration(:final declaredFragment) => declaredFragment?.element,
  ClassTypeAlias(:final declaredFragment) => declaredFragment?.element,
  EnumDeclaration(:final declaredFragment) => declaredFragment?.element,
  _ => null,
};

/// One layer of the chain of a class below a mixin it applies: a mixin
/// applied below it, or the members a class declares itself.
typedef _Layer = ({InterfaceType type, bool isMixin});

/// The layers below the mixin at [index] of the clause [types] of
/// [owner], from the nearest on: the mixins before it in the clause, then
/// for each superclass its own members and the mixins it applies, the
/// last one first.
Iterable<_Layer> _layersBelow(
  InterfaceElement owner,
  List<NamedType> types,
  int index,
) sync* {
  for (final mixin in types.take(index).toList().reversed) {
    if (mixin.type case final InterfaceType type) {
      yield (type: type, isMixin: true);
    }
  }
  for (
    var type = owner.thisType.superclass;
    type != null;
    type = type.superclass
  ) {
    if (type.isDartCoreObject) return;
    yield (type: type, isMixin: false);
    for (final mixin in type.mixins.reversed) {
      yield (type: mixin, isMixin: true);
    }
  }
}

/// Whether [mixin] is applied in [layers] with nothing between that
/// declares a member of the name of one of its own.
bool _isAppliedBelow(InterfaceType mixin, Iterable<_Layer> layers) {
  final names = _memberNamesOf(mixin.element);
  if (names == null) return false;
  for (final layer in layers) {
    if (layer.isMixin && layer.type == mixin) return true;
    final declared = _memberNamesOf(layer.type.element);
    if (declared == null || declared.any(names.contains)) return false;
  }
  return false;
}

/// The names of the instance members [element] declares itself, or
/// `null` where it declares an instance field with an initializer.
Set<String>? _memberNamesOf(InterfaceElement element) {
  final fields = element.fields.where((field) => !field.isStatic);
  if (fields.any(
    (field) => field.isOriginDeclaration && field.hasInitializer,
  )) {
    return null;
  }
  return {
    for (final ExecutableElement member in [
      ...element.methods,
      ...element.getters,
      ...element.setters,
    ])
      if (!member.isStatic) ?member.name,
  };
}

/// The mixin of the violation at [site], or `null` where there is none
/// to delete.
NamedType? _mixinAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final mixin = node?.thisOrAncestorOfType<NamedType>();
  final clause = mixin?.parent;
  if (mixin == null || clause is! WithClause || mixin.offset != site.offset) {
    return null;
  }
  if (clause.mixinTypes.length == 1 && clause.parent is ClassTypeAlias) {
    return null;
  }
  return repeatedMixinsOf(clause).contains(mixin) ? mixin : null;
}

bool _isDeletable(FixSite site) => switch (_mixinAt(site)) {
  final mixin? => switch ((_rangeOf(mixin), mixin.parent?.beginToken)) {
    (final range?, final first?) => !hasCommentInside(range, first),
    _ => false,
  },
  null => false,
};

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_mixinAt(site) case final mixin?) {
    if (_rangeOf(mixin) case final range?) builder.addDeletion(range);
  }
}

/// What a fix deletes to take [mixin] out of its clause: the whole clause
/// from the end of the code before it where it is the only mixin, else
/// the mixin as an item of the clause; `null` where it stands in no
/// clause.
SourceRange? _rangeOf(NamedType mixin) {
  final clause = mixin.parent;
  if (clause is! WithClause) return null;
  if (clause.mixinTypes.length > 1) return rangeTakingOutItem(mixin);
  final start = clause.withKeyword.previous?.end ?? clause.offset;
  return SourceRange(start, clause.end - start);
}
