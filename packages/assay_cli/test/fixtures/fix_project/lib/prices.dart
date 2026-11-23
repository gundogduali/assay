/// The sum of [prices].
int total(List<int> prices) {
  var sum = 0;
  for (final price in prices) {
    sum += price;
  }
  // for (var index = 0; index < prices.length; index++) {
  //   sum += prices[index];
  // }
  return sum;
}
