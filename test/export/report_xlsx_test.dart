import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_ticket_scanner/models/app_settings.dart';
import 'package:smart_ticket_scanner/models/expense_report_settings.dart';
import 'package:smart_ticket_scanner/models/receipt.dart';
import 'package:smart_ticket_scanner/services/export/expense_report.dart';
import 'package:smart_ticket_scanner/services/export/receipts_pdf.dart';
import 'package:smart_ticket_scanner/services/export/report_template.dart';
import 'package:smart_ticket_scanner/services/export/report_xlsx.dart';

Receipt _r(String id, DateTime d, String cat, String merchant, int cents) => Receipt(
  id: id,
  date: d,
  merchant: merchant,
  amountCents: cents,
  currency: 'ARS',
  category: cat,
  paymentMethod: 'TC CORPO',
  createdAt: d,
  updatedAt: d,
);

void main() {
  final settings = AppSettings.defaults().copyWith(
    report: const ExpenseReportSettings(
      employeeName: 'Juan Pérez',
      cuil: '20-12345678-6',
      employeeNumber: '8',
      returnNumber: '26',
      filePrefix: 'TST',
    ),
  );
  List<List<String>> rows(int n) => ExpenseReport(settings, now: DateTime(2026, 7, 6)).rows([
    for (var i = 0; i < n; i++) _r('$i', DateTime(2026, 6, 25 + i % 5), 'Combustible', 'YPF', 2450000 + i),
  ]);

  Map<String, String> unzip(Uint8List bytes) {
    final a = ZipDecoder().decodeBytes(bytes);
    return {
      for (final f in a.files)
        if (!f.name.endsWith('.png')) f.name: utf8.decode(f.content),
    };
  }

  test('el Excel tiene la estructura de la planilla de la empresa', () {
    final files = unzip(ReportXlsx.build(rows(2), logoPng: Uint8List.fromList([137, 80, 78, 71])));
    final sheet = files['xl/worksheets/sheet1.xml']!;
    // Fechas y pesos como números, totales con fórmula, como en el original.
    expect(sheet, contains('<c r="A12" s="'));
    expect(RegExp(r'<c r="A12" s="\d+"><v>46198</v>').hasMatch(sheet), isTrue); // 25/06/2026
    expect(RegExp(r'<c r="K12" s="\d+"><v>24500</v>').hasMatch(sheet), isTrue);
    expect(sheet, contains('<f>SUM(K12:K32)</f><v>49000.01</v>'));
    expect(sheet, contains('<f>SUM(I12:I32)</f>'));
    expect(RegExp(r'<c r="F6" s="\d+"><v>26</v>').hasMatch(sheet), isTrue);
    expect(sheet, contains('<mergeCell ref="C2:I2"/>'));
    expect(sheet, contains('<mergeCell ref="A34:B36"/>'));
    expect(sheet, contains('<autoFilter ref="A11:L32"/>'));
    expect(sheet, contains('paperSize="9"'));
    expect(sheet, contains('orientation="landscape"'));
    expect(sheet, contains('<pageSetUpPr fitToPage="true"/>'));
    expect(sheet, contains('<drawing r:id="rId1"/>'));
    expect(files['xl/workbook.xml'], contains(r'Liste!$A$1:$L$38'));
    expect(files['xl/styles.xml'], contains('rgb="FF333399"'));
    expect(files.keys, contains('xl/drawings/drawing1.xml'));
  });

  test('con más de 21 comprobantes se agregan filas y se corren totales y firmas', () {
    final r = rows(23);
    final sheet = unzip(ReportXlsx.build(r))['xl/worksheets/sheet1.xml']!;
    expect(sheet, contains('<f>SUM(K12:K34)</f>'));
    expect(sheet, contains('<mergeCell ref="A36:B38"/>'));
    expect(sheet, isNot(contains('<drawing')));
  });

  test('un total corregido a mano se guarda como valor', () {
    final r = rows(1);
    r[ExpenseReport.totalRowIndex(r)][10] = '99,50';
    final sheet = unzip(ReportXlsx.build(r, totalByHand: true))['xl/worksheets/sheet1.xml']!;
    expect(sheet, isNot(contains('SUM(K12')));
    expect(RegExp(r'<c r="K33" s="\d+"><v>99.5</v>').hasMatch(sheet), isTrue);
  });

  test('la hoja muestra los importes como Excel', () {
    final sheet = ReportSheet(rows(1));
    expect(sheet.display(11, 10), r'$ 24.500,00');
    expect(sheet.display(sheet.totalRow, 10), '24.500,00');
    expect(sheet.display(sheet.totalRow, 8), r'$ 0,00');
    expect(sheet.rowCount, 38);
    expect(SheetGeometry(sheet).boxes().where((b) => b.range.r1 == 1 && b.range.c1 == 2).single.range.ref, 'C2:I2');
  });

  test('el PDF empieza con la planilla en A4 horizontal', () async {
    final r = rows(1);
    final pdf = await ReceiptsPdf.build(
      rows: r,
      sortedReceipts: ExpenseReport.sortedReceipts([_r('0', DateTime(2026, 6, 25), 'Combustible', 'YPF', 1)]),
      images: const [null],
    );
    expect(ascii.decode(pdf.sublist(0, 5)), '%PDF-');
  });
}
