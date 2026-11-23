// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get title => 'Demo';

  @override
  String get testOnly => 'Nur in Tests';

  @override
  String get unusedEntry => 'Niemand liest das';

  @override
  String greeting(String name) {
    return 'Hallo $name';
  }

  @override
  String itemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Stück',
      one: 'eins',
      zero: 'keine',
    );
    return '$_temp0';
  }

  @override
  String get overrideOnly => 'Durch Deutsch';

  @override
  String get viaExtension => 'Durch die Erweiterung';
}
