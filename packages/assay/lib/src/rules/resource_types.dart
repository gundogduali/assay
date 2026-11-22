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

  /// Whether [type] is the subscription of `dart:async`.
  static bool isSubscription(DartType? type) =>
      type is InterfaceType &&
      type.element.name == 'StreamSubscription' &&
      type.element.library.isDartAsync;
}
