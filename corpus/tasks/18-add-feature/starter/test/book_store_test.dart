import 'package:flutter_test/flutter_test.dart';
import 'package:reading_list/data/book_store.dart';

void main() {
  test('lists unfinished books before finished ones', () {
    final store = BookStore();
    final first = store.add(title: 'One', author: 'A', suggestedBy: 'X');
    store.add(title: 'Two', author: 'B', suggestedBy: 'Y');

    store.setFinished(first.id, finished: true);

    expect(store.books.map((book) => book.title), ['Two', 'One']);
    expect(store.finishedCount, 1);
  });

  test('puts a removed book back where it was', () {
    final store = BookStore();
    store.add(title: 'One', author: 'A', suggestedBy: 'X');
    final second = store.add(title: 'Two', author: 'B', suggestedBy: 'Y');
    store.add(title: 'Three', author: 'C', suggestedBy: 'Z');

    final removed = store.remove(second.id);
    expect(store.books.map((book) => book.title), ['One', 'Three']);

    store.restore(removed ?? second);
    expect(store.books.map((book) => book.title), ['One', 'Two', 'Three']);
  });

  test('tells its listeners about a change', () {
    final store = BookStore();
    var calls = 0;
    store.addListener(() => calls++);

    store.add(title: 'One', author: 'A', suggestedBy: 'X');

    expect(calls, 1);
  });
}
