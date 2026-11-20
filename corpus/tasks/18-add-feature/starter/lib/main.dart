import 'package:flutter/material.dart';

import 'app.dart';
import 'data/book_store.dart';

void main() {
  runApp(ReadingListApp(store: BookStore.withSamples()));
}
