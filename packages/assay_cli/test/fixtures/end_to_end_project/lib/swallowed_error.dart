void runQuietly(void Function() task) {
  try {
    task();
  } catch (error) {}
}
