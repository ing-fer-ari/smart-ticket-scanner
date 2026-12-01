import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:smart_ticket_scanner/models/app_settings.dart';
import 'package:smart_ticket_scanner/models/expense_report_settings.dart';
import 'package:smart_ticket_scanner/models/receipt.dart';
import 'package:smart_ticket_scanner/services/export/expense_report.dart';
import 'package:smart_ticket_scanner/services/export/receipts_pdf.dart';

Receipt _r(String id, DateTime date, String merchant, int cents, {String? category}) => Receipt(
  id: id,
  date: date,
  merchant: merchant,
  amountCents: cents,
  currency: 'ARS',
  category: category,
  paymentMethod: 'TC CORPO',
  createdAt: date,
  updatedAt: date,
);

Uint8List _ticketPhoto(int w, int h) {
  final im = img.Image(width: w, height: h);
  img.fill(im, color: img.ColorRgb8(240, 240, 240));
  img.fillRect(im, x1: 10, y1: 10, x2: w ~/ 2, y2: h ~/ 3, color: img.ColorRgb8(20, 20, 20));
  return img.encodePng(im);
}

void main() {
  final settings = AppSettings.defaults().copyWith(
    report: const ExpenseReportSettings(employeeName: 'Juan Pérez', cuil: '20-12345678-6', filePrefix: 'AJF'),
  );

  test('el PDF lleva el mismo nombre que el CSV', () {
    expect(ReceiptsPdf.fileNameFor('AJF_JUN_2026_GASTOS.csv'), 'AJF_JUN_2026_GASTOS.pdf');
    expect(ReceiptsPdf.fileNameFor('informe'), 'informe.pdf');
  });

  test('las fotos grandes se pasan a JPEG y se achican', () {
    final out = ReceiptsPdf.compactImage(_ticketPhoto(1200, 3000))!;
    expect(out.sublist(0, 2), [0xFF, 0xD8]);
    final decoded = img.decodeJpg(out)!;
    expect(decoded.height, ReceiptsPdf.maxImageSide);
    expect(decoded.width, 640);
  });

  test('un JPEG liviano se incrusta tal cual y una imagen ilegible da null', () {
    final small = img.encodeJpg(img.Image(width: 200, height: 400), quality: 80);
    expect(identical(ReceiptsPdf.compactImage(small), small), isTrue);
    expect(ReceiptsPdf.compactImage(Uint8List.fromList(utf8.encode('no es una imagen'))), isNull);
  });

  test('arma portada + una página por ticket, con o sin foto', () async {
    final receipts = [
      _r('b', DateTime(2026, 6, 10), 'YPF Salta', 5340705, category: 'Combustible'),
      _r('a', DateTime(2026, 6, 3), 'Peaje Ruta 9', 120000, category: 'Peajes'),
    ];
    final report = ExpenseReport(settings, now: DateTime(2026, 7, 1));
    final rows = report.rows(receipts);
    final sorted = ExpenseReport.sortedReceipts(receipts);
    expect(sorted.first.id, 'a');

    final pdf = await ReceiptsPdf.build(
      rows: rows,
      sortedReceipts: sorted,
      images: [ReceiptsPdf.compactImage(_ticketPhoto(800, 1600)), null],
    );
    expect(ascii.decode(pdf.sublist(0, 5)), '%PDF-');
    expect(pdf.length, greaterThan(5000));
  });
}
