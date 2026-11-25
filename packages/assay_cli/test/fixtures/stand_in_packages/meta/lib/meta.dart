/// A stand-in for the meta library: declarations only. The library has
/// its name, as the real one does, by which the analyzer knows its
/// annotations.
library meta;

/// The annotation that marks a class, and every class that extends or
/// implements it, as one whose objects do not change.
const Immutable immutable = Immutable();

/// The class of [immutable].
final class Immutable {
  /// Creates the annotation, with the reason the class does not change.
  const Immutable([this.reason = '']);

  /// Why the class does not change.
  final String reason;
}
