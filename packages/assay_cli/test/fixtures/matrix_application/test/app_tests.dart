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

  group('lengths', () {
    test('of an empty text', () {
      final length = lengthOf('');
      expect(length, 0);
      expect(length, 0);
    });

    test('of an empty text', () {
      expect(lengthOf(''), 0);
    });
  });

  group('widths', () {});
}
