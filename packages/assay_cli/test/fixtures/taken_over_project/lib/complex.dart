/// How many letters of [grid] are among the first ten of the alphabet.
int scoreOf(List<List<List<List<List<String>>>>> grid) {
  var score = 0;
  for (final plane in grid) {
    for (final row in plane) {
      for (final cell in row) {
        for (final part in cell) {
          for (final letter in part) {
            if (letter == 'a' ||
                letter == 'b' ||
                letter == 'c' ||
                letter == 'd' ||
                letter == 'e' ||
                letter == 'f' ||
                letter == 'g' ||
                letter == 'h' ||
                letter == 'i' ||
                letter == 'j') {
              score++;
            }
          }
        }
      }
    }
  }
  return score;
}
