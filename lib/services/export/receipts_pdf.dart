import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../models/receipt.dart';
import 'expense_report.dart';
import 'report_template.dart';

/// PDF de comprobantes que acompaña al CSV del informe de gastos: una portada con el
/// resumen y el índice, y una página por ticket con su foto, en el mismo orden que las
/// filas de la planilla.
class ReceiptsPdf {
  /// Lado máximo de las fotos dentro del PDF (suficiente para leer el ticket impreso).
  static const maxImageSide = 1600;

  /// Fotos más livianas que esto y ya en JPEG se incrustan tal cual.
  static const _keepAsIsBytes = 700 * 1024;

  /// `AJF_JUN_2026_GASTOS.csv` → `AJF_JUN_2026_GASTOS.pdf`.
  static String fileNameFor(String csvName) {
    final base = csvName.toLowerCase().endsWith('.csv') ? csvName.substring(0, csvName.length - 4) : csvName;
    return '$base.pdf';
  }

  static bool _isJpeg(Uint8List b) => b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;

  /// Deja la foto en JPEG y de un tamaño razonable para mandar por mail.
  /// Devuelve null si no se puede leer.
  static Uint8List? compactImage(Uint8List bytes) {
    if (_isJpeg(bytes) && bytes.length <= _keepAsIsBytes) return bytes;
    var im = img.decodeImage(bytes);
    if (im == null) return null;
    im = img.bakeOrientation(im);
    final side = im.width > im.height ? im.width : im.height;
    if (side > maxImageSide) {
      im = im.width >= im.height
          ? img.copyResize(im, width: maxImageSide, interpolation: img.Interpolation.average)
          : img.copyResize(im, height: maxImageSide, interpolation: img.Interpolation.average);
    }
    return img.encodeJpg(im, quality: 80);
  }

  /// [rows] son las filas de la planilla (con las correcciones manuales) y [images] las fotos
  /// de los comprobantes en el orden de [ExpenseReport.sortedReceipts] (null = sin foto).
  static Future<Uint8List> build({
    required List<List<String>> rows,
    required List<Receipt> sortedReceipts,
    required List<Uint8List?> images,
    Uint8List? logo,
  }) async {
    final doc = pw.Document(title: _cell(rows, 1, 2), author: _cell(rows, 7, 1), creator: 'Smart Ticket');
    final logoImage = logo == null ? null : pw.MemoryImage(logo);
    final count = sortedReceipts.length;

    // ------------------------------------- planilla, igual que la de Excel
    doc.addPage(sheetPage(rows, logoImage));

    // --------------------------------------------------- un ticket por página
    for (var i = 0; i < count; i++) {
      final r = ExpenseReport.headerRow + i;
      final bytes = i < images.length ? images[i] : null;
      final header = [
        'Fila ${r + 1}',
        _cell(rows, r, 0),
        _cell(rows, r, 2),
        _cell(rows, r, 7),
        _amountOf(rows, r),
        _cell(rows, r, 8),
      ].where((e) => e.trim().isNotEmpty).join('  ·  ');
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          build: (ctx) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                color: PdfColors.grey200,
                child: pw.Text(header, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
              ),
              pw.SizedBox(height: 8),
              pw.Expanded(
                child: bytes == null
                    ? pw.Center(
                        child: pw.Text('Sin foto disponible', style: const pw.TextStyle(color: PdfColors.grey)),
                      )
                    : pw.Center(child: pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.contain)),
              ),
              _footer(ctx),
            ],
          ),
        ),
      );
    }
    return doc.save();
  }

  /// La planilla en una hoja A4 horizontal, con los mismos márgenes, colores, bordes y logo
  /// que el Excel de la empresa (ajustada a una página, como su configuración de impresión).
  static pw.Page sheetPage(List<List<String>> rows, pw.ImageProvider? logo) {
    final sheet = ReportSheet(rows);
    final geo = SheetGeometry(sheet);
    final format = PdfPageFormat.a4.landscape;
    const marginX = 0.7 * 72, marginY = 0.75 * 72;
    const pxToPt = 0.75;
    final availW = format.width - 2 * marginX;
    final availH = format.height - 2 * marginY;
    final scale = [1.0, availW / (geo.width * pxToPt), availH / (geo.height * pxToPt)].reduce((a, b) => a < b ? a : b);
    double u(double px) => px * pxToPt * scale;

    PdfColor color(int argb) => PdfColor.fromInt(argb);
    pw.BorderSide side(TSide? s) =>
        s == null ? pw.BorderSide.none : pw.BorderSide(color: color(s.color), width: s.style == 'hair' ? 0.25 : 0.6);

    final boxes = geo.boxes();
    final children = <pw.Widget>[];
    // Primero rellenos y textos, después los bordes para que ningún relleno los tape.
    for (final b in boxes) {
      final xf = sheet.xf(b.r, b.c);
      final font = xf.fontData;
      final text = sheet.display(b.r, b.c);
      final amount = sheet.isAmountCell(b.r, b.c);
      final h = switch (xf.h) {
        HAlign.center => 0.0,
        HAlign.right => 1.0,
        HAlign.left => -1.0,
        HAlign.general => amount ? 1.0 : -1.0,
      };
      // En el PDF el eje vertical crece hacia arriba: 1 = arriba.
      final v = switch (xf.v) {
        VAlign.top => 1.0,
        VAlign.center => 0.0,
        VAlign.bottom => -1.0,
      };
      // Como en Excel, el texto sin ajuste se extiende sobre las celdas vacías de la derecha.
      final width = h < 0 && !xf.wrap ? geo.overflowWidth(b) : b.width;
      final lineHeight = font.size * 1.25 * 96 / 72;
      final multiLine = xf.wrap && b.height >= lineHeight * 2;
      if (xf.fillColor != null) {
        children.add(
          pw.Positioned(
            left: u(b.left),
            top: u(b.top),
            child: pw.Container(width: u(b.width), height: u(b.height), color: color(xf.fillColor!)),
          ),
        );
      }
      if (text.isEmpty) continue;
      children.add(
        pw.Positioned(
          left: u(b.left),
          top: u(b.top),
          child: pw.Container(
            width: u(width),
            height: u(b.height),
            padding: pw.EdgeInsets.symmetric(horizontal: u(2)),
            alignment: pw.Alignment(h, v),
            child: _fit(
              multiLine,
              pw.Text(
                text,
                maxLines: multiLine ? 3 : 1,
                softWrap: multiLine,
                textAlign: h == 0 ? pw.TextAlign.center : (h > 0 ? pw.TextAlign.right : pw.TextAlign.left),
                style: pw.TextStyle(
                  fontSize: font.size * scale,
                  color: color(font.color),
                  fontWeight: font.bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                  fontStyle: font.italic ? pw.FontStyle.italic : pw.FontStyle.normal,
                  decoration: font.underline ? pw.TextDecoration.underline : null,
                  lineSpacing: 0,
                ),
              ),
            ),
          ),
        ),
      );
    }
    for (final b in boxes) {
      final br = b.border;
      if (br.left == null && br.right == null && br.top == null && br.bottom == null) continue;
      children.add(
        pw.Positioned(
          left: u(b.left),
          top: u(b.top),
          child: pw.Container(
            width: u(b.width),
            height: u(b.height),
            decoration: pw.BoxDecoration(
              border: pw.Border(left: side(br.left), right: side(br.right), top: side(br.top), bottom: side(br.bottom)),
            ),
          ),
        ),
      );
    }
    if (logo != null) {
      final l = geo.logoBox;
      children.add(
        pw.Positioned(
          left: u(l.left),
          top: u(l.top),
          child: pw.SizedBox(
            width: u(l.width),
            height: u(l.height),
            child: pw.Image(logo, fit: pw.BoxFit.contain),
          ),
        ),
      );
    }
    return pw.Page(
      pageFormat: format,
      margin: const pw.EdgeInsets.symmetric(horizontal: marginX, vertical: marginY),
      build: (ctx) => pw.Align(
        alignment: pw.Alignment.topLeft,
        child: pw.SizedBox(
          width: u(geo.width),
          height: u(geo.height),
          child: pw.Stack(children: children),
        ),
      ),
    );
  }

  /// Una línea que no entra se achica hasta caber (Excel la cortaría en pantalla, pero se lee igual).
  static pw.Widget _fit(bool multiLine, pw.Widget text) =>
      multiLine ? pw.ClipRect(child: text) : pw.FittedBox(fit: pw.BoxFit.scaleDown, child: text);

  static pw.Widget _footer(pw.Context ctx) => pw.Container(
    alignment: pw.Alignment.centerRight,
    margin: const pw.EdgeInsets.only(top: 6),
    child: pw.Text(
      'Página ${ctx.pageNumber} de ${ctx.pagesCount}',
      style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
    ),
  );

  static String _cell(List<List<String>> rows, int r, int c) =>
      r >= 0 && r < rows.length && c < rows[r].length ? rows[r][c] : '';

  /// Importe de la fila: "Pesos" (K) o, si es otra moneda, "Total" (L).
  static String _amountOf(List<List<String>> rows, int r) {
    final pesos = _cell(rows, r, 10).trim();
    if (pesos.isNotEmpty) return '\$ ${_pretty(pesos)}';
    return _cell(rows, r, 11).trim();
  }

  /// "53407,05" → "53.407,05" (y "53407.05" → "53,407.05") para leerlo mejor en el PDF.
  static String _pretty(String amount) {
    final m = RegExp(r'^(-?)(\d+)([.,]\d+)?$').firstMatch(amount.trim());
    if (m == null) return amount;
    final dec = m.group(3);
    final thousands = dec != null && dec.startsWith('.') ? ',' : '.';
    final digits = m.group(2)!;
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write(thousands);
      buf.write(digits[i]);
    }
    return '${m.group(1)}$buf${dec ?? ''}';
  }
}
