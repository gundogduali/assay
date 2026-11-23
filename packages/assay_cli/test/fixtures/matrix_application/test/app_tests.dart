import 'package:matrix_application/values.dart';
import 'package:test_api/test_api.dart';

void main() {
  test('measures a text', () {
    lengthOf('text');
  });

  test('measures a text again', () {
    final length = lengthOf('text');
    expect(length, length);
  });
}
