import '../foundation/locale.dart';
import 'framework.dart';

abstract class LocalizationsDelegate<T> {
  const LocalizationsDelegate();

  Future<T> load(Locale locale);

  bool isSupported(Locale locale);

  bool shouldReload(covariant LocalizationsDelegate<T> old);
}

abstract final class Localizations {
  external static T? of<T>(BuildContext context, Type type);
}
