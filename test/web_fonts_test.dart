import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// The app is used at a cold-room door, where there is often no signal. A
/// Flutter web build whose font manifest has no `Roboto` family downloads one
/// from `fonts.gstatic.com` as it starts, and the engine asks Google Fonts for
/// a Noto font for any glyph the loaded fonts miss. These tests fail the build
/// if either fetch can come back.
void main() {
  final pubspec = File('pubspec.yaml').readAsStringSync();
  final roboto = File('assets/fonts/Roboto-Regular.ttf');

  test('a Roboto family is bundled and every file it names is there', () {
    expect(
      RegExp(r'^\s*-\s*family:\s*Roboto\s*$', multiLine: true)
          .hasMatch(pubspec),
      isTrue,
      reason: 'pubspec.yaml must declare a font family named Roboto; without '
          'it the web engine fetches Roboto from fonts.gstatic.com',
    );

    final assets = RegExp(r'asset:\s*(assets/fonts/\S+)')
        .allMatches(pubspec)
        .map((m) => m.group(1)!)
        .toList();
    expect(assets, isNotEmpty);
    for (final asset in assets) {
      expect(File(asset).existsSync(), isTrue, reason: '$asset is missing');
    }
    expect(assets, contains(roboto.path));
  });

  test('nothing pulls a font over the network', () {
    expect(pubspec.contains('google_fonts'), isFalse);
    final index = File('web/index.html').readAsStringSync();
    for (final needle in const <String>[
      'fonts.googleapis.com',
      'fonts.gstatic.com',
      '@font-face',
    ]) {
      expect(index.contains(needle), isFalse, reason: 'web/index.html: $needle');
    }
  });

  test('every character in lib/ is one the bundled Roboto can draw', () {
    final covered = _coverage(roboto);
    // Sanity: the degree sign and middle dot the UI uses are in there.
    expect(covered, containsAll(<int>[0x00B0, 0x00B7]));

    final offences = <String>{};
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      for (final rune in entity.readAsStringSync().runes) {
        if (rune > 0x7F && !covered.contains(rune)) {
          offences.add(
            '${entity.path}: U+${rune.toRadixString(16).toUpperCase()} '
            '(${String.fromCharCode(rune)})',
          );
        }
      }
    }

    expect(
      offences,
      isEmpty,
      reason: 'a character outside the bundled font makes the web build fetch '
          'a Noto font from Google Fonts. Comments count, because a character '
          'in a comment is one copy-paste away from a label. Use a character '
          'Roboto has (-> not an arrow, (c) not a symbol).',
    );
  });
}

/// The code points a TrueType font's Unicode cmap covers. Only the BMP
/// (format 4) subtable is read: anything above U+FFFF, emoji included, counts
/// as uncovered, which is what the web engine would decide too.
Set<int> _coverage(File file) {
  final font = ByteData.sublistView(file.readAsBytesSync());

  int? cmap;
  final tableCount = font.getUint16(4);
  for (var i = 0; i < tableCount; i++) {
    final record = 12 + 16 * i;
    final tag = String.fromCharCodes(
      Uint8List.sublistView(font, record, record + 4),
    );
    if (tag == 'cmap') cmap = font.getUint32(record + 8);
  }
  if (cmap == null) throw StateError('${file.path}: no cmap table');

  int? format4;
  final subtableCount = font.getUint16(cmap + 2);
  for (var i = 0; i < subtableCount; i++) {
    final record = cmap + 4 + 8 * i;
    final platform = font.getUint16(record);
    final encoding = font.getUint16(record + 2);
    final offset = cmap + font.getUint32(record + 4);
    final unicode = platform == 0 || (platform == 3 && encoding == 1);
    if (unicode && font.getUint16(offset) == 4) format4 = offset;
  }
  if (format4 == null) throw StateError('${file.path}: no Unicode cmap');

  final segmentBytes = font.getUint16(format4 + 6);
  final ends = format4 + 14;
  final starts = ends + segmentBytes + 2; // + the reservedPad field
  final covered = <int>{};
  for (var i = 0; i < segmentBytes; i += 2) {
    final start = font.getUint16(starts + i);
    final end = font.getUint16(ends + i);
    if (start == 0xFFFF) continue; // the required terminating segment
    for (var code = start; code <= end; code++) {
      covered.add(code);
    }
  }
  return covered;
}
