import 'package:l10n_project/l10n/app_localizations_en.dart';
import 'package:test_api/test_api.dart';

void main() {
  test('names the entry used only here', () {
    expect(AppLocalizationsEn().testOnly, 'Only in tests');
  });
}
