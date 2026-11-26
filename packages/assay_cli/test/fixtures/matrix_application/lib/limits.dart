/// An address made of seven parts.
String address(
  String street,
  String number,
  String city,
  String zip,
  String region,
  String country,
  String planet,
) => [street, number, city, zip, region, country, planet].join(' ');

/// The sum of every number of [grid].
int sumOf(List<List<List<List<List<int>>>>> grid) {
  var sum = 0;
  for (final plane in grid) {
    for (final row in plane) {
      for (final cell in row) {
        for (final part in cell) {
          for (final number in part) {
            sum += number;
          }
        }
      }
    }
  }
  return sum;
}

/// Whether [letter] is one of the first sixteen letters.
bool isEarly(String letter) =>
    letter == 'a' ||
    letter == 'b' ||
    letter == 'c' ||
    letter == 'd' ||
    letter == 'e' ||
    letter == 'f' ||
    letter == 'g' ||
    letter == 'h' ||
    letter == 'i' ||
    letter == 'j' ||
    letter == 'k' ||
    letter == 'l' ||
    letter == 'm' ||
    letter == 'n' ||
    letter == 'o' ||
    letter == 'p';

/// A mark for each number of [grid]: `+` for an even one over [high] and
/// `-` for one under [low] or below zero, doubled past twice the bound.
List<String> marksOf(List<List<int>> grid, int low, int high) {
  final marks = <String>[];
  for (final row in grid) {
    for (final number in row) {
      if (number > high && number.isEven) {
        marks.add(number > high * 2 ? '++' : '+');
      } else if (number < low || number.isNegative) {
        marks.add(number < low * 2 ? '--' : '-');
      } else {
        marks.add('.');
      }
    }
  }
  return marks;
}
