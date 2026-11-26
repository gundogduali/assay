// Each function here is over one limit of the strict preset, the last over
// two, and the file is over its tuned length limit.
//
// The file is kept whole as an example of the limits.
// ignore_for_file: max_file_length

int manyParameters(int a, int b, int c, int d, int e) => a + b + c + d + e;

// A parameter list that mirrors the five columns of a table row.
// ignore: max_parameters
int suppressedParameters(int a, int b, int c, int d, int e) => a;

int deeplyNested(List<List<int>> rows) {
  var count = 0;
  for (final row in rows) {
    for (final cell in row) {
      if (cell > 0) {
        while (count < cell) {
          count++;
        }
      }
    }
  }
  return count;
}

String nameOf(int digit) {
  switch (digit) {
    case 0:
      return 'zero';
    case 1:
      return 'one';
    case 2:
      return 'two';
    case 3:
      return 'three';
    case 4:
      return 'four';
    case 5:
      return 'five';
    case 6:
      return 'six';
    case 7:
      return 'seven';
    case 8:
      return 'eight';
    case 9:
      return 'nine';
  }
  return 'many';
}

List<String> longList() {
  return [
    'item 1',
    'item 2',
    'item 3',
    'item 4',
    'item 5',
    'item 6',
    'item 7',
    'item 8',
    'item 9',
    'item 10',
    'item 11',
    'item 12',
    'item 13',
    'item 14',
    'item 15',
    'item 16',
    'item 17',
    'item 18',
    'item 19',
    'item 20',
    'item 21',
    'item 22',
    'item 23',
    'item 24',
    'item 25',
    'item 26',
    'item 27',
    'item 28',
    'item 29',
    'item 30',
    'item 31',
    'item 32',
    'item 33',
    'item 34',
    'item 35',
    'item 36',
    'item 37',
    'item 38',
    'item 39',
    'item 40',
    'item 41',
  ];
}

int nestedCount(List<List<List<int>>> planes) {
  var count = 0;
  for (final plane in planes) {
    for (final row in plane) {
      for (final cell in row) {
        if (cell > 0) {
          count += cell.isEven ? cell : 1;
        } else {
          count--;
        }
      }
    }
  }
  return count;
}
