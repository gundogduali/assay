// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get title => 'Demo';

  @override
  String get testOnly => 'Only in tests';

  @override
  String get unusedEntry => 'Nobody reads this';

  @override
  String greeting(String name) {
    return 'Hello $name';
  }

  @override
  String itemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: 'one item',
      zero: 'no items',
    );
    return '$_temp0';
  }

  @override
  String get overrideOnly => 'Through German';

  @override
  String get viaExtension => 'Through the extension';
}
