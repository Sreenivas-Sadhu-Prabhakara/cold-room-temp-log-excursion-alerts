import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/model.dart';

/// Reads and writes the whole cold-room log to the device's own storage,
/// as one JSON document under one key. No server, no sync, no socket.
class BookRepository {
  BookRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a device that would not hand over storage: the app still checks
  /// readings, it just cannot keep anything, and says so.
  BookRepository.unavailable() : _prefs = null;

  static const String storageKey = 'cold_room_log_book.v1';

  /// Where an unreadable document is moved aside, so the next save cannot
  /// overwrite the only copy of someone's temperature records.
  static const String quarantineKey = 'cold_room_log_book.unreadable';

  final SharedPreferences? _prefs;

  bool get isPersistent => _prefs != null;

  Future<Book> load() async {
    final prefs = _prefs;
    final raw = prefs?.getString(storageKey);
    if (prefs == null || raw == null || raw.isEmpty) return Book.empty;
    try {
      return Book.fromJson(jsonDecode(raw));
    } on FormatException {
      await prefs.setString(quarantineKey, raw);
      return Book.empty;
    }
  }

  /// False if the platform refused to store it.
  Future<bool> save(Book book) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(storageKey, jsonEncode(book.toJson()));
  }

  Future<bool> clear() async => await _prefs?.remove(storageKey) ?? true;
}
