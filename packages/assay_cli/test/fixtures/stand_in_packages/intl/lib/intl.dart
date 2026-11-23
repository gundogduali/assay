/// A stand-in for the intl library: declarations only.
library;

abstract final class Intl {
  external static String canonicalizedLocale(String? aLocale);

  external static T pluralLogic<T>(
    num howMany, {
    T? zero,
    T? one,
    T? two,
    T? few,
    T? many,
    required T other,
    String? locale,
  });

  external static T selectLogic<T>(Object choice, Map<Object, T> cases);
}
