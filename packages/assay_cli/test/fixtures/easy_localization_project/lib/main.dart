import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

import 'generated/locale_keys.g.dart';

Future<void> main() async {
  await EasyLocalization.ensureInitialized();
  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('de')],
      path: 'assets/translations',
      fallbackLocale: const Locale('en'),
      child: const Home(code: 'network'),
    ),
  );
}

class Home extends StatelessWidget {
  const Home({super.key, required this.code});

  final String code;

  @override
  Widget build(BuildContext context) => Text(
    [
      'title'.tr(),
      tr('greeting'),
      context.tr('home.subtitle'),
      'items'.plural(3),
      LocaleKeys.profile_name.tr(),
      'errors.$code'.tr(),
      'about'.tr(),
    ].join(' '),
  );
}
