/// Sorts [names] and stores them.
void save(List<String> names) {
  /* names.clear(); */
  names.sort();
  store(names); // print(names);
}

/// Stores [names], and says how many it stored.
int store(List<String> names) => names.length;

// void load() {
//   store([]);
// }
