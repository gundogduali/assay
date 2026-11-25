import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/declaration_fact.dart';
import 'package:assay_cli/src/cross_file/element_keys.dart';

/// The warnings of the analyzer that report a declaration that nothing in
/// its library uses, as `unused_code` reports one that nothing in the
/// project refers to: where the SDK that runs reports one of them at the
/// place of a result, `unused_code` leaves the place to it.
///
/// The analyzer judges a declaration that cannot be reached from outside
/// its library, by a count of uses of its own:
///
/// - of the top level, a private class, mixin, enum, extension type, type
///   alias, function, variable, getter or setter; not an extension, named
///   or not, nor a class alias, nor a class marked `@JS`;
/// - of the members, a private one, a static one of a private type, and
///   every member of a private extension or of one without a name; not a
///   public instance member of a type, which a value of the type, or of a
///   public subtype, can reach from outside;
/// - a constructor with a name that is private, of a private type, or a
///   generative one of an enum, where its type has another constructor
///   too: the only constructor of a type is there to keep it from being
///   made.
///
/// A field and a value of an enum are reported as [unusedField] where
/// nothing reads them, the others as [unusedElement]. Every release of the
/// SDK that runs assay, from 3.11 on, reports the same of every form; the
/// tests hold each form against the standard analysis of the SDK that
/// runs them.
abstract final class SdkUnusedCode {
  /// The warning `unused_element`.
  static const unusedElement = SdkDiagnostic.warning(
    'unused_element',
    since: _oldest,
  );

  /// The warning `unused_field`.
  static const unusedField = SdkDiagnostic.warning(
    'unused_field',
    since: _oldest,
  );

  /// The oldest release of the SDK that runs assay. Both warnings are older
  /// than it.
  static const _oldest = SdkRelease(3, 11);

  /// The warning that reports [element] where nothing in its library uses
  /// it, or `null` where the analyzer judges no declaration of its kind
  /// and place.
  static SdkDiagnostic? of(Element element) =>
      switch (element.enclosingElement) {
        LibraryElement() => _ofTopLevel(element),
        final InstanceElement container => _ofMember(element, container),
        _ => null,
      };

  static SdkDiagnostic? _ofTopLevel(Element element) => switch (element) {
    ExtensionElement() || ClassElement(isMixinApplication: true) => null,
    ClassElement(:final metadata) when metadata.hasJS => null,
    _ => element.isPrivate ? unusedElement : null,
  };

  static SdkDiagnostic? _ofMember(Element member, InstanceElement container) =>
      switch (member) {
        ConstructorElement() => _ofConstructor(member, container),
        FieldElement(:final isStatic) =>
          member.isPrivate || (container.isPrivate && isStatic)
              ? unusedField
              : null,
        ExecutableElement() => _ofExecutable(member, container),
        _ => null,
      };

  static SdkDiagnostic? _ofExecutable(
    ExecutableElement member,
    InstanceElement container,
  ) {
    final isReachable =
        member.isPublic &&
        (container.isPublic ||
            (container is InterfaceElement && !member.isStatic));
    return isReachable ? null : unusedElement;
  }

  static SdkDiagnostic? _ofConstructor(
    ConstructorElement constructor,
    InstanceElement container,
  ) {
    if (container is! InterfaceElement || container.constructors.length < 2) {
      return null;
    }
    final isReachable =
        constructor.isPublic &&
        container.isPublic &&
        !(container is EnumElement && constructor.isGenerative);
    return isReachable ? null : unusedElement;
  }
}

/// The key by which the analyzer's count of uses knows [declaration]: its
/// key, and for a setter written out the key with `=` after it, for the
/// analyzer counts the uses of a getter and of a setter of one name apart
/// where both are written out.
String sdkKeyOf(DeclarationFact declaration) =>
    declaration.kind == DeclarationKind.setter
    ? '${declaration.key}='
    : declaration.key;

/// What the analyzer's own count of uses, which its warnings of unused
/// code rest on, counts as a use where the cross-file pass does not, as
/// the one walk over a file notes it (see [keys]).
final class SdkUseNotes {
  /// The keys, as [sdkKeyOf] makes them, of the declarations that the
  /// analyzer counts as used where the pass does not count a use:
  ///
  /// - one that refers to itself where the analyzer counts that: the
  ///   analyzer leaves out a reference to a class from inside the class,
  ///   and to a function or a method from its own body, but not from a
  ///   function declared inside it; it counts a reference to a mixin, an
  ///   enum or an extension type from inside itself, to a variable from its
  ///   own initializer, and to a getter from its setter. A reference in a
  ///   comment it never counts;
  /// - a public constructor of the class that a public type alias names;
  /// - a constructor that a mixin application forwards, where the project
  ///   calls the constructor that forwards to it. The analyzer counts that
  ///   use from 3.12 on; on 3.11 it reports such a constructor where
  ///   `unused_code` does too.
  final keys = <String>{};

  InterfaceElement? _class;
  ExecutableElement? _function;
  bool _isInComment = false;

  /// Runs [visit], the walk into [node], which declares [element], with
  /// [node] as the innermost class or function that the analyzer tells a
  /// reference from, where it is one; and notes the constructors that
  /// [node], a public type alias, uses for the analyzer without naming
  /// them.
  void within(Declaration node, Element? element, void Function() visit) {
    _noteConstructorsNamedBy(node);
    final outerClass = _class;
    final outerFunction = _function;
    if (node is ClassDeclaration && element is InterfaceElement) {
      _class = element;
    } else if ((node is FunctionDeclaration || node is MethodDeclaration) &&
        element is ExecutableElement) {
      _function = element;
    }
    visit();
    _class = outerClass;
    _function = outerFunction;
  }

  /// Runs [visit], the walk into a comment.
  void inComment(void Function() visit) {
    _isInComment = true;
    visit();
    _isInComment = false;
  }

  /// Notes a reference to [element]: one to a constructor that a mixin
  /// application forwards to another is a use of that other as well, and
  /// of the one that forwards to it in turn.
  void noteUse(Element element) {
    for (
      var forwarded = _forwardedBy(element);
      forwarded != null;
      forwarded = _forwardedBy(forwarded)
    ) {
      if (keyOf(forwarded)?.key case final key?) keys.add(key);
    }
  }

  /// Notes a reference to [element], known by [key], from inside the
  /// declaration of [key] itself, which the pass does not count as a use.
  void noteFromInside(Element element, String key) {
    final referred = element.baseElement;
    if (_isInComment ||
        identical(referred, _class) ||
        identical(referred, _function)) {
      return;
    }
    keys.add(switch (referred) {
      SetterElement(isOriginDeclaration: true) => '$key=',
      _ => key,
    });
  }

  void _noteConstructorsNamedBy(Declaration node) {
    if (node case GenericTypeAlias(
      :final name,
      type: NamedType(:final InterfaceType type),
    ) when !name.lexeme.startsWith('_')) {
      for (final constructor in type.constructors) {
        if (constructor.isPrivate) continue;
        if (keyOf(constructor)?.key case final key?) keys.add(key);
      }
    }
  }

  /// The constructor that [element] forwards to, where it is a constructor
  /// of a mixin application.
  static ConstructorElement? _forwardedBy(Element element) => switch (element) {
    ConstructorElement(
      enclosingElement: ClassElement(isMixinApplication: true),
      :final superConstructor,
    ) =>
      superConstructor,
    _ => null,
  };
}
