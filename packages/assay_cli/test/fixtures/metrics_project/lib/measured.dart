/// A cart of prices.
class Cart {
  Cart(this.prices) {
    prices.sort();
  }

  final List<int> prices;

  int get count => prices.length;

  int total({int discount = 0}) {
    var sum = 0;
    for (final price in prices) {
      if (price > 0) {
        sum += price;
      }
    }
    return sum - discount;
  }

  static Cart empty() => Cart([]);
}

/// Something with a price.
mixin Priced {
  int get price;

  bool isFree() => price == 0;
}

/// The largest of [values].
int largest(List<int> values) {
  int pick(int a, int b) => a > b ? a : b;
  return values.fold(0, (best, value) => pick(best, value));
}
