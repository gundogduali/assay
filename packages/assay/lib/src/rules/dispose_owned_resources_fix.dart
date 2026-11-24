import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rules/dispose_owned_resources.dart';
import 'package:assay/src/rules/dispose_place.dart';
import 'package:assay/src/rules/owned_resources.dart';
import 'package:assay/src/rules/released_out_of_sight.dart';
import 'package:assay/src/rules/resource_release.dart';
import 'package:assay/src/rules/resource_types.dart';
import 'package:assay/src/suppression/suppression.dart';
import 'package:assay/src/suppression/suppression_scanner.dart';

/// The fix of `dispose_owned_resources`: it adds the release call of each
/// resource that the `State` creates and never releases to its `dispose`,
/// and adds a `dispose` that releases them and then calls `super.dispose()`
/// where the `State` has none. The fix adds code only.
///
/// The calls are those of every resource of the `State` that the rule
/// reports and no suppression hides, in the order their fields are
/// declared, and the fix of each violation in the `State` writes them all,
/// in one edit: so the fixes of several violations make one `dispose`, and
/// `assay fix` releases them all in one pass. A call that returns a future
/// is handed to `unawaited`, with `dart:async` imported where it is not;
/// where that import would go into another file, as from a part, or would
/// change an import that is there, or where `unawaited` is not the one of
/// `dart:async`, the resource is not released by the fix.
///
/// The fix is not available where the release cannot be added
/// mechanically: where the release call of the resource cannot be decided,
/// see [releaseOf], and where there is no place for it, see
/// [disposePlaceIn], also where a name that the existing `dispose` declares
/// hides the field, or that `dispose` assigns the field. Nor is it
/// available where the resource may be released where the rule does not
/// look, so that the release the fix adds could be a second one, which
/// throws for a change notifier: by another class, see
/// [mayBeReleasedByAnotherClass], or by the class outside what `dispose`
/// reaches or under another name, see [releasedOutOfSight].
const disposeOwnedResourcesFix = RuleFix(
  description: "Release the State's resources in 'dispose'",
  write: _write,
  isAvailableAt: _isAvailableAt,
);

bool _isAvailableAt(FixSite site) => _releasesFor(site) != null;

void _write(FixSite site, DartFileEditBuilder builder) {
  final planned = _releasesFor(site);
  if (planned == null) return;
  final (place, releases) = planned;
  final unawaited = releases.any((release) => release.returnsFuture)
      ? _unawaitedIn(builder)
      : null;
  builder.addSimpleInsertion(
    place.offset,
    place.textFor([
      for (final release in releases)
        if (release.returnsFuture && unawaited != null)
          '$unawaited(${release.call});'
        else
          '${release.call};',
    ]),
  );
}

/// The name under which `unawaited` of `dart:async` can be called in the
/// file that [builder] edits, which imports it there where it is not.
String _unawaitedIn(DartFileEditBuilder builder) {
  final prefix = builder
      .importLibraryElement(_dartAsync, showName: _unawaited)
      .prefix;
  return prefix == null ? _unawaited : '$prefix.$_unawaited';
}

final Uri _dartAsync = Uri.parse('dart:async');
const _unawaited = 'unawaited';

/// The place of the release calls in the `State` of the violation at
/// [site], and the calls, in the order their fields are declared; `null`
/// where the fix is not available for the violation.
(DisposePlace, List<ResourceRelease>)? _releasesFor(FixSite site) {
  final declaration = _fieldAt(site);
  final node = declaration?.thisOrAncestorOfType<ClassDeclaration>();
  if (declaration == null || node == null) return null;
  final types = ResourceTypes(
    site.parameters.valueOf(DisposeOwnedResources.extraDisposables),
  );
  final unreleased = unreleasedResourcesOf(node, types);
  final place = _placeIn(node, site.unit.content);
  if (place == null ||
      !unreleased.any((resource) => resource.declaration == declaration)) {
    return null;
  }
  final releases = _releasable(node, unreleased, place, site).toList();
  return releases.any((release) => release.resource.declaration == declaration)
      ? (place, releases)
      : null;
}

/// The releases of the members of [unreleased], the resources of the
/// `State` [node] that the rule reports, that the fix writes at [place] for
/// the violation at [site]: of each resource that no suppression hides, no
/// name at [place] hides and nothing out of the sight of `dispose` may
/// release, whose release can be decided, see [releaseOf], and whose
/// future, where its release returns one, can be handed to `unawaited`,
/// see [_canCallUnawaited].
Iterable<ResourceRelease> _releasable(
  ClassDeclaration node,
  List<OwnedResource> unreleased,
  DisposePlace place,
  FixSite site,
) sync* {
  final suppressions = suppressionsOf(site.unit);
  final outOfSight = releasedOutOfSight(node, unreleased);
  final canCallUnawaited = _canCallUnawaited(site.unit);
  for (final resource in unreleased) {
    if (place.hides(resource) ||
        outOfSight.contains(resource) ||
        _isSilenced(resource, site, suppressions)) {
      continue;
    }
    final release = releaseOf(resource, node, site.unit.libraryElement);
    if (release != null && (canCallUnawaited || !release.returnsFuture)) {
      yield release;
    }
  }
}

/// Whether the fix can call `unawaited` of `dart:async` in [unit] with an
/// edit of [unit] that adds and changes nothing else: `unawaited` is the one
/// of `dart:async` there already, or nothing of that name is visible and
/// [unit] is the file of its library, which imports `dart:async` without
/// hiding it, or not at all, so that an import can be added or a `show`
/// extended. In a part, the import would have to go into another file,
/// which a fix does not edit; an import that hides `unawaited` would have
/// to change; and where the file declares an `unawaited` of its own, or
/// another library gives one, the call would be to that one.
bool _canCallUnawaited(ResolvedUnit unit) {
  final visible = unit.unit.declaredFragment?.scope.lookup(_unawaited).getter;
  if (visible != null) return visible.library?.uri == _dartAsync;
  return unit.unit.directives.every(_leavesUnawaitedToImport);
}

/// Whether [directive] leaves `unawaited` of `dart:async` to be imported
/// by the fix in the file it stands in: it is no `part of`, and no import
/// of `dart:async` that hides `unawaited`.
bool _leavesUnawaitedToImport(Directive directive) => switch (directive) {
  PartOfDirective() => false,
  ImportDirective(:final uri, :final combinators)
      when uri.stringValue == '$_dartAsync' =>
    !combinators.any(
      (combinator) =>
          combinator is HideCombinator &&
          combinator.hiddenNames.any((name) => name.name == _unawaited),
    ),
  _ => true,
};

/// The place of the release calls in the `State` [node], whose file has
/// the text [text]: `null` where there is none, see [disposePlaceIn], and
/// where another class may release its resources, see
/// [mayBeReleasedByAnotherClass].
DisposePlace? _placeIn(ClassDeclaration node, String text) =>
    mayBeReleasedByAnotherClass(node) ? null : disposePlaceIn(node, text);

/// The declaration of the field whose name is the text at [site], or
/// `null` where the text there is no longer one.
VariableDeclaration? _fieldAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  return node is VariableDeclaration &&
          node.name.offset == site.offset &&
          node.name.length == site.length
      ? node
      : null;
}

/// Whether one of [suppressions] hides the violation at the field of
/// [resource]: it names the rule, in either form, or is the blanket form.
bool _isSilenced(
  OwnedResource resource,
  FixSite site,
  List<Suppression> suppressions,
) {
  final line = site.unit.lineInfo
      .getLocation(resource.declaration.name.offset)
      .lineNumber;
  return suppressions.any(
    (suppression) =>
        suppression.silencesRule(_rule, line: line) ||
        suppression.silences(_blanketForm, line: line),
  );
}

const _rule = 'dispose_owned_resources';
const _blanketForm = 'type=lint';
