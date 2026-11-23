import 'package:easy_localization/easy_localization.dart';
import 'package:test_api/test_api.dart';

void main() {
  test('names the key used only here', () {
    expect('testKey'.tr(), 'Only in tests');
  });
}
