/// Minimal RFC 4180 CSV: quoted fields, doubled quotes, CRLF or LF.
library;

/// Quotes a field only when it has to.
String csvField(String s) {
  if (s.contains(RegExp(r'[",\r\n]'))) return '"${s.replaceAll('"', '""')}"';
  return s;
}

String csvRow(List<Object> fields) =>
    fields.map((f) => csvField('$f')).join(',');

/// Splits [text] into rows of fields on [sep]. Blank lines are dropped.
/// Throws [FormatException] on an unterminated quote.
List<List<String>> parseCsv(String text, {String sep = ','}) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  var i = 0;

  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    endField();
    if (!(row.length == 1 && row.first.trim().isEmpty)) rows.add(row);
    row = <String>[];
  }

  while (i < text.length) {
    final c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"' && field.isEmpty) {
      quoted = true;
    } else if (c == sep) {
      endField();
    } else if (c == '\n') {
      endRow();
    } else if (c != '\r') {
      field.write(c);
    }
    i++;
  }
  if (quoted) throw const FormatException('A quoted field is never closed');
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}
