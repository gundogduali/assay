import 'package:flutter/widgets.dart';

import 'german.dart';
import 'l10n/app_localizations.dart';
import 'l10n_extension.dart';

void main() {}

/// The locales and delegates the app is localized with.
final localization = (
  delegates: AppLocalizations.localizationsDelegates,
  locales: AppLocalizations.supportedLocales,
);

class Home extends StatelessWidget {
  const Home({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Text(
      '${strings?.title} ${strings?.itemCount(3)} '
      '${context.l10n.viaExtension} ${germanText()}',
    );
  }
}
