import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// The types that have to be released, each with the name of the method
/// that releases it.
final class ResourceTypes {
  /// Creates the types every project has to release, together with the
  /// types of the project's own: each of their names with the name of the
  /// method that releases it.
  const ResourceTypes(this._ofProject);

  /// The types of the project's own, by name.
  final Map<String, String> _ofProject;

  static const _ofDartAsync = {
    'StreamSubscription': 'cancel',
    'Timer': 'cancel',
    'StreamController': 'close',
  };

  static const _ofFlutter = {
    'ChangeNotifier': 'dispose',
    'AnimationController': 'dispose',
    'Ticker': 'dispose',
  };

  /// The names of the methods that release a value of [type]: one for each
  /// resource type that [type] is or has among its supertypes. Empty when
  /// [type] is no resource.
  Set<String> releaseMethodsOf(DartType type) {
    if (type is! InterfaceType) return const {};
    return {
      for (final element in [
        type.element,
        for (final supertype in type.element.allSupertypes) supertype.element,
      ])
        ?_releaseMethodOf(element),
    };
  }

  String? _releaseMethodOf(InterfaceElement element) {
    final name = element.name;
    if (name == null) return null;
    final ofProject = _ofProject[name];
    if (ofProject != null) return ofProject;
    if (element.library.isDartAsync) return _ofDartAsync[name];
    if (isDeclaredInFlutter(element)) return _ofFlutter[name];
    return null;
  }

  /// Whether [name], the name of a method, says that the method releases
  /// what it is called on: it is `dispose`, `cancel` or `close`, or has one
  /// of them as a word of its own, as `disposeSafely` and `safeDispose`
  /// have. A word that only starts like one of them, as in `isClosed`, does
  /// not say so.
  static bool saysRelease(String name) => _word
      .allMatches(name)
      .any((word) => _releaseWords.contains(word[0]?.toLowerCase()));

  /// The words that say release in the name of a method.
  static const _releaseWords = {'dispose', 'cancel', 'close'};

  /// A word of a name: a letter with the lower-case letters and the digits
  /// that follow it.
  static final _word = RegExp('[A-Za-z][a-z0-9]*');

  /// Whether [type] is the subscription of `dart:async`.
  static bool isSubscription(DartType? type) =>
      type is InterfaceType &&
      type.element.name == 'StreamSubscription' &&
      type.element.library.isDartAsync;
}
