import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../models/receipt.dart';
import 'expense_report.dart';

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
    final totalRow = ExpenseReport.totalRowIndex(rows);
    final count = sortedReceipts.length;

    // ------------------------------------------------------------ portada
    String info(String label, String value) => value.trim().isEmpty ? '' : '$label: ${value.trim()}';
    final details = [
      info('Empleado', _cell(rows, 7, 1)),
      info('Posición', _cell(rows, 7, 5)),
      info('No. CUIL', _cell(rows, 7, 9)),
      info('Department', _cell(rows, 8, 1)),
      info('Superior', _cell(rows, 8, 5)),
      info('No. de devolución', _cell(rows, 5, 5)),
      info('Período', '${_cell(rows, 4, 9)} al ${_cell(rows, 5, 9)}'),
    ].where((e) => e.isNotEmpty).toList();

    final tableRows = <List<String>>[
      for (var i = 0; i < count; i++)
        () {
          final r = ExpenseReport.headerRow + i;
          return [
            '${r + 1}',
            _cell(rows, r, 0),
            _cell(rows, r, 2),
            _cell(rows, r, 7),
            _cell(rows, r, 8),
            _amountOf(rows, r),
            '${i + 2}',
          ];
        }(),
    ];

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        footer: _footer,
        build: (ctx) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Comprobantes', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 4),
                    pw.Text(_cell(rows, 1, 2), style: const pw.TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              if (logoImage != null) pw.SizedBox(height: 36, child: pw.Image(logoImage)),
            ],
          ),
          pw.SizedBox(height: 16),
          for (final d in details) pw.Padding(padding: const pw.EdgeInsets.only(bottom: 2), child: pw.Text(d)),
          pw.SizedBox(height: 10),
          pw.Text(
            '$count comprobante${count == 1 ? '' : 's'} · Total pesos: \$ ${_pretty(_cell(rows, totalRow, 10))}',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 16),
          if (tableRows.isNotEmpty)
            pw.TableHelper.fromTextArray(
              headers: const ['Fila', 'Fecha', 'Item', 'Observaciones', 'Moneda', 'Importe', 'Pág.'],
              data: tableRows,
              headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
              cellStyle: const pw.TextStyle(fontSize: 9),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
              cellAlignments: const {0: pw.Alignment.center, 5: pw.Alignment.centerRight, 6: pw.Alignment.center},
              columnWidths: const {
                0: pw.FixedColumnWidth(28),
                1: pw.FixedColumnWidth(58),
                2: pw.FlexColumnWidth(2),
                3: pw.FlexColumnWidth(3),
                4: pw.FlexColumnWidth(1.6),
                5: pw.FixedColumnWidth(72),
                6: pw.FixedColumnWidth(36),
              },
            ),
        ],
      ),
    );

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
