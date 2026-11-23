/// A stand-in for the localizations library of Flutter: declarations only.
library;

import 'package:flutter/widgets.dart';

abstract final class GlobalMaterialLocalizations {
  static const LocalizationsDelegate<Object> delegate = _Delegate();
}

abstract final class GlobalCupertinoLocalizations {
  static const LocalizationsDelegate<Object> delegate = _Delegate();
}

abstract final class GlobalWidgetsLocalizations {
  static const LocalizationsDelegate<Object> delegate = _Delegate();
}

class _Delegate extends LocalizationsDelegate<Object> {
  const _Delegate();

  @override
  external Future<Object> load(Locale locale);

  @override
  external bool isSupported(Locale locale);

  @override
  external bool shouldReload(_Delegate old);
}
