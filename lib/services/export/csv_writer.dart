import 'dart:convert';
import 'dart:typed_data';

/// Generador CSV compatible con Excel (UTF-8 con BOM opcional, CRLF, comillas RFC 4180).
class CsvWriter {
  const CsvWriter({this.separator = ';', this.bom = true});

  final String separator;
  final bool bom;

  String field(String v) {
    final needsQuotes =
        v.contains(separator) ||
        v.contains('"') ||
        v.contains('\n') ||
        v.contains('\r') ||
        v.startsWith(' ') ||
        v.endsWith(' ');
    final escaped = v.replaceAll('"', '""');
    return needsQuotes ? '"$escaped"' : escaped;
  }

  String buildString(List<List<String>> rows) {
    final b = StringBuffer();
    for (final row in rows) {
      b.write(row.map(field).join(separator));
      b.write('\r\n');
    }
    return b.toString();
  }

  Uint8List build(List<List<String>> rows) {
    final body = utf8.encode(buildString(rows));
    if (!bom) return Uint8List.fromList(body);
    return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...body]);
  }
}
