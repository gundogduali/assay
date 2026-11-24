/// Counts down from [start].
int countdown(int start) {
  var count = start;
  // The old loop stays for comparison until the new one is measured.
  // ignore: no_commented_out_code
  // while (count > 0) count--;
  count -= start;
  return count;
}
