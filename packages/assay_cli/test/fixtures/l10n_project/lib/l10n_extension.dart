import 'package:flutter/widgets.dart';

import 'l10n/app_localizations.dart';

extension Localized on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this)!;
}
