import 'package:flutter/foundation.dart';

@immutable
class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.suggestedBy,
    this.finished = false,
  });

  final int id;
  final String title;
  final String author;

  /// The member of the group who suggested the book.
  final String suggestedBy;

  final bool finished;

  Book copyWith({
    String? title,
    String? author,
    String? suggestedBy,
    bool? finished,
  }) {
    return Book(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      suggestedBy: suggestedBy ?? this.suggestedBy,
      finished: finished ?? this.finished,
    );
  }
}
