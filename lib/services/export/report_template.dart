import '../ocr/amount_parser.dart';
import 'expense_report.dart';

part 'report_template_data.dart';

enum HAlign { general, left, center, right }

enum VAlign { top, center, bottom }

class TFont {
  const TFont(
    this.size,
    this.name, {
    this.color = 0xFF000000,
    this.bold = false,
    this.italic = false,
    this.underline = false,
  });
  final double size;
  final String name;
  final int color;
  final bool bold;
  final bool italic;
  final bool underline;
}

/// Un lado de un borde: estilo de Excel ("thin" o "hair") y color ARGB.
class TSide {
  const TSide(this.style, this.color);
  final String style;
  final int color;
}

class TBorder {
  const TBorder(this.left, this.right, this.top, this.bottom);
  final TSide? left;
  final TSide? right;
  final TSide? top;
  final TSide? bottom;
}

/// Formato de celda (como un "xf" de Excel).
class TXf {
  const TXf(this.numFmt, this.font, this.fill, this.border, this.h, this.v, {this.wrap = false});
  final int numFmt;
  final int font;
  final int fill;
  final int border;
  final HAlign h;
  final VAlign v;
  final bool wrap;

  TFont get fontData => _fonts[font];
  int? get fillColor => _fills[fill];
  TBorder get borderData => _borders[border];
}

class TRow {
  const TRow(this.height, this.xfs);

  /// Alto en puntos.
  final double height;

  /// Formato de cada columna A–L (número de formato original).
  final List<int> xfs;
}

/// Rango de celdas combinadas (0-based, inclusivo).
class CellRange {
  const CellRange(this.r1, this.c1, this.r2, this.c2);
  final int r1;
  final int c1;
  final int r2;
  final int c2;

  bool contains(int r, int c) => r >= r1 && r <= r2 && c >= c1 && c <= c2;
  String get ref => '${cellRef(r1, c1)}:${cellRef(r2, c2)}';
}

String colName(int c) => String.fromCharCode(65 + c);
String cellRef(int r, int c) => '${colName(c)}${r + 1}';

/// Datos de la planilla original que comparten el Excel, el PDF y la vista previa.
class ReportTemplate {
  static const fonts = _fonts;
  static const fills = _fills;
  static const borders = _borders;
  static const xfs = _xfs;
  static const colWidths = _colWidths;

  /// Formatos de número personalizados de la planilla.
  static const numFmtCodes = <int, String>{
    164: 'General',
    165: '@',
    166: '#,##0.00',
    167: 'dd/mm/yyyy',
    168: 'dd/mmm',
    169: '#,##0.00\\ [\$€-407]',
    170: '[\$\$-2C0A]\\ #,##0.00',
    171: '"R\$ "#,##0.00',
  };

  /// Ancho de una columna en píxeles (fuente Arial 10 de Excel: 7 px por carácter + margen).
  static double colPixels(int c) => (_colWidths[c] * 7 + 5).roundToDouble();

  /// Alto de una fila en píxeles a partir de puntos.
  static double rowPixels(double points) => points * 96 / 72;
}

/// La hoja del informe tal como se imprime: las filas de [ExpenseReport.rows] (con las
/// correcciones manuales) más cuatro filas finales para firmas y notas.
class ReportSheet {
  ReportSheet(this.rows);

  final List<List<String>> rows;

  static const columnCount = ExpenseReport.columnCount;
  static const firstDataRow = ExpenseReport.headerRow; // 0-based: fila 12 de la planilla
  static const _extraFootRows = 4;

  int get totalRow => ExpenseReport.totalRowIndex(rows);
  int get footRow => totalRow + 1;
  int get lastDataRow => totalRow - 1;
  int get rowCount => rows.length + _extraFootRows;

  bool isDataRow(int r) => r >= firstDataRow && r < totalRow;

  TRow templateRow(int r) {
    if (r < _headRows.length) return _headRows[r];
    if (r < totalRow) return _dataRow;
    if (r == totalRow) return _totalRow;
    return _footRows[(r - footRow).clamp(0, _footRows.length - 1)];
  }

  double rowHeight(int r) => templateRow(r).height;
  int xfId(int r, int c) => templateRow(r).xfs[c];
  TXf xf(int r, int c) => _xfs[xfId(r, c)]!;

  String raw(int r, int c) => r < rows.length && c < rows[r].length ? rows[r][c] : '';

  /// Celdas combinadas, como en la planilla original (las de firmas se corren si hay más filas).
  List<CellRange> get merges => [
    const CellRange(0, 0, 1, 1), // logo
    const CellRange(0, 2, 0, 8),
    const CellRange(0, 10, 1, 11), // fecha
    const CellRange(1, 2, 1, 8), // título
    const CellRange(2, 8, 2, 11), // para uso interno
    const CellRange(3, 0, 3, 11),
    const CellRange(4, 1, 4, 2),
    const CellRange(4, 4, 5, 4),
    const CellRange(4, 5, 4, 6),
    const CellRange(4, 8, 5, 8),
    const CellRange(4, 9, 4, 10),
    const CellRange(5, 5, 5, 6),
    const CellRange(5, 9, 5, 10),
    const CellRange(7, 1, 7, 2),
    const CellRange(7, 5, 7, 6),
    const CellRange(7, 9, 7, 10),
    const CellRange(8, 1, 8, 2),
    const CellRange(8, 5, 8, 6),
    const CellRange(8, 9, 8, 10),
    CellRange(footRow, 0, footRow + 2, 1),
    CellRange(footRow, 2, footRow + 2, 3),
    CellRange(footRow, 4, footRow + 2, 7),
  ];

  /// Rango combinado que contiene la celda (o null).
  CellRange? mergeAt(int r, int c) {
    for (final m in merges) {
      if (m.contains(r, c)) return m;
    }
    return null;
  }

  /// Celdas que en el Excel van como número con formato de pesos o de importe.
  bool isAmountCell(int r, int c) => (isDataRow(r) && c == 10) || (r == totalRow && (c == 8 || c == 9 || c == 10));

  /// Celdas que en el Excel van como fecha.
  bool isDateCell(int r, int c) => (isDataRow(r) && c == 0) || (c == 9 && (r == 4 || r == 5));

  /// Celdas con números enteros (No. de devolución y No. de empleado).
  bool isIntegerCell(int r, int c) => (r == 5 && c == 5) || (r == 8 && c == 9);

  /// Texto como lo muestra Excel con el formato de la celda.
  String display(int r, int c) {
    final v = raw(r, c);
    if (v.trim().isEmpty || !isAmountCell(r, c)) return v;
    final cents = AmountParser.parseToCents(v);
    if (cents == null) return v;
    final n = formatAmount(cents);
    return xf(r, c).numFmt == 170 ? '\$ $n' : n;
  }

  /// 1492037,93 → "1.492.037,93".
  static String formatAmount(int cents) {
    final neg = cents < 0;
    final abs = cents.abs();
    final digits = (abs ~/ 100).toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
      buf.write(digits[i]);
    }
    return '${neg ? '-' : ''}$buf,${(abs % 100).toString().padLeft(2, '0')}';
  }

  /// "dd/MM/yyyy" → fecha (null si no es una fecha).
  static DateTime? parseDate(String s) {
    final m = RegExp(r'^\s*(\d{1,2})/(\d{1,2})/(\d{2,4})\s*$').firstMatch(s);
    if (m == null) return null;
    var y = int.parse(m.group(3)!);
    if (y < 100) y += 2000;
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(1)!);
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    return DateTime.utc(y, mo, d);
  }
}

/// Una celda (o un rango combinado) ubicada en la hoja, en píxeles.
class CellBox {
  const CellBox(this.range, this.left, this.top, this.width, this.height, this.border);
  final CellRange range;
  final double left;
  final double top;
  final double width;
  final double height;

  /// Bordes visibles del bloque (de las celdas de sus orillas).
  final TBorder border;

  int get r => range.r1;
  int get c => range.c1;
}

/// Posición de cada celda de la hoja, para dibujarla igual en el PDF y en la vista previa.
class SheetGeometry {
  SheetGeometry(this.sheet) {
    xs = [0];
    for (var c = 0; c < ReportSheet.columnCount; c++) {
      xs.add(xs.last + ReportTemplate.colPixels(c));
    }
    ys = [0];
    for (var r = 0; r < sheet.rowCount; r++) {
      ys.add(ys.last + ReportTemplate.rowPixels(sheet.rowHeight(r)));
    }
  }

  final ReportSheet sheet;
  late final List<double> xs;
  late final List<double> ys;

  double get width => xs.last;
  double get height => ys.last;

  /// Logo dentro del bloque A1:B2, como en la planilla original (en píxeles).
  ({double left, double top, double width, double height}) get logoBox {
    const emuPerPx = 9525.0;
    return (
      left: 241200 / emuPerPx,
      top: ys[1] + 56160 / emuPerPx,
      width: 1288800 / emuPerPx,
      height: 312200 / emuPerPx,
    );
  }

  /// Ancho disponible para el texto de [b]: el suyo más el de las celdas vacías y sin
  /// combinar que le siguen en la fila (Excel deja que el texto se extienda sobre ellas).
  double overflowWidth(CellBox b) {
    if (b.range.r1 != b.range.r2) return b.width;
    var c2 = b.range.c2;
    while (c2 + 1 < ReportSheet.columnCount &&
        sheet.raw(b.r, c2 + 1).trim().isEmpty &&
        sheet.mergeAt(b.r, c2 + 1) == null) {
      c2++;
    }
    return xs[c2 + 1] - xs[b.range.c1];
  }

  /// Todas las celdas a dibujar; los rangos combinados aparecen una sola vez.
  List<CellBox> boxes() {
    final merges = sheet.merges;
    final out = <CellBox>[];
    for (var r = 0; r < sheet.rowCount; r++) {
      for (var c = 0; c < ReportSheet.columnCount; c++) {
        CellRange range = CellRange(r, c, r, c);
        var skip = false;
        for (final m in merges) {
          if (m.contains(r, c)) {
            if (m.r1 != r || m.c1 != c) skip = true;
            range = m;
            break;
          }
        }
        if (skip) continue;
        final border = TBorder(
          sheet.xf(range.r1, range.c1).borderData.left,
          sheet.xf(range.r1, range.c2).borderData.right,
          sheet.xf(range.r1, range.c1).borderData.top,
          sheet.xf(range.r2, range.c1).borderData.bottom,
        );
        out.add(
          CellBox(
            range,
            xs[range.c1],
            ys[range.r1],
            xs[range.c2 + 1] - xs[range.c1],
            ys[range.r2 + 1] - ys[range.r1],
            border,
          ),
        );
      }
    }
    return out;
  }
}
