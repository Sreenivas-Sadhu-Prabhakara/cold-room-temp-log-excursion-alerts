import 'package:flutter/widgets.dart';

import '../data/book_store.dart';

/// Hands the log down the tree and rebuilds what depends on it.
class BookScope extends InheritedNotifier<BookStore> {
  const BookScope({
    required BookStore super.notifier,
    required super.child,
    super.key,
  });

  static BookStore of(BuildContext context) {
    final store = context
        .dependOnInheritedWidgetOfExactType<BookScope>()
        ?.notifier;
    assert(store != null, 'No BookScope above this widget');
    return store!;
  }

  static BookStore read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<BookScope>();
    assert(scope?.notifier != null, 'No BookScope above this widget');
    return scope!.notifier!;
  }
}
