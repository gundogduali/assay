/// Whether [one] and [other], each what a YAML or a JSON text holds, hold the
/// same: maps with the same keys in the same order, lists with the same
/// entries in the same order, and values that are equal.
///
/// It is how an edit of a text is checked: the edited text is read again
/// and compared with what it should hold.
bool sameInOrder(Object? one, Object? other) {
  if (one is Map<Object?, Object?> && other is Map<Object?, Object?>) {
    return sameInOrder(
      [
        for (final entry in one.entries) [entry.key, entry.value],
      ],
      [
        for (final entry in other.entries) [entry.key, entry.value],
      ],
    );
  }
  if (one is List<Object?> && other is List<Object?>) {
    if (one.length != other.length) return false;
    for (var index = 0; index < one.length; index++) {
      if (!sameInOrder(one[index], other[index])) return false;
    }
    return true;
  }
  return one == other;
}
