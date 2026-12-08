import 'package:flutter/foundation.dart';

import '../domain/clock.dart';
import '../domain/model.dart';
import 'book_repository.dart';

/// Holds the log the app is showing and writes every change straight to the
/// device. All arithmetic and every rule live in `lib/domain`; this class
/// only hands out ids, reads the clock and decides when to save.
class BookStore extends ChangeNotifier {
  BookStore(
    this._repository, [
    Book initial = Book.empty,
    int Function()? clock,
  ]) : _book = initial,
       _clock = clock ?? (() => stampOf(DateTime.now()));

  final BookRepository _repository;
  final int Function() _clock;
  Book _book;
  Book get book => _book;

  /// The current wall-clock minute.
  int now() => _clock();

  bool get isPersistent => _repository.isPersistent;

  /// Set when the last write could not be stored.
  String? _saveError;
  String? get saveError => _saveError;

  int _sequence = 0;

  String newId(String prefix) {
    _sequence++;
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$stamp-$_sequence';
  }

  /// Applies [change] at the current minute; returns the refusal message,
  /// or null when it was done.
  Future<String?> apply(Book Function(Book, int now) change) async {
    final Book next;
    try {
      next = change(_book, now());
    } on LogException catch (e) {
      return e.message;
    }
    _book = next;
    notifyListeners();
    final ok = await _repository.save(next);
    final error = ok ? null : 'This device would not store the last change.';
    if (error != _saveError) {
      _saveError = error;
      notifyListeners();
    }
    return null;
  }

  Future<void> deleteEverything() async {
    await _repository.clear();
    _book = Book.empty;
    notifyListeners();
  }
}
