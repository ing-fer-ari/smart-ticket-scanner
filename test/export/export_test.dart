import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_ticket_scanner/models/app_settings.dart';
import 'package:smart_ticket_scanner/models/receipt.dart';
import 'package:smart_ticket_scanner/services/export/csv_writer.dart';
import 'package:smart_ticket_scanner/services/export/export_service.dart';
import 'package:smart_ticket_scanner/services/export/xlsx_writer.dart';

Receipt _r(
  String id,
  DateTime date,
  int cents, {
  String merchant = 'Coto',
  String? category = 'Supermercado',
  String currency = 'ARS',
  String? notes,
}) => Receipt(
  id: id,
  date: date,
  time: '18:42:07',
  merchant: merchant,
  amountCents: cents,
  currency: currency,
  category: category,
  paymentMethod: 'Efectivo',
  cuit: '30-68731043-4',
  receiptNumber: '0001-00000001',
  vatCents: 21000,
  notes: notes,
  customValues: const {'cf1': 'Proyecto X'},
  createdAt: DateTime(2026, 11, 30, 10),
  updatedAt: DateTime(2026, 11, 30, 10),
);

void main() {
  final receipts = [
    _r('a', DateTime(2026, 11, 14), 1525050, notes: 'Compra; semanal "grande"'),
    _r('b', DateTime(2026, 10, 2), 100000, merchant: 'YPF', category: 'Combustible'),
  ];

  group('CsvWriter', () {
    test('comillas y separador', () {
      const w = CsvWriter(separator: ';', bom: false);
      expect(
        w.buildString([
          ['a;b', 'c"d', 'e'],
        ]),
        '"a;b";"c""d";e\r\n',
      );
    });
    test('BOM UTF-8', () {
      final bytes = const CsvWriter(bom: true).build([
        ['ñ'],
      ]);
      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      expect(utf8.decode(bytes.sublist(3)), 'ñ\r\n');
    });
  });

  group('ExportService CSV', () {
    test('formato argentino por defecto', () {
      final s = AppSettings.defaults();
      final csv = utf8.decode(ExportService(s).buildCsv(receipts).sublist(3));
      final lines = csv.split('\r\n');
      expect(lines.first, startsWith('Fecha;Hora;Comercio;Importe;Moneda;Categoría'));
      expect(lines[1], startsWith('14/11/2026;18:42;Coto;15250,50;ARS;Supermercado;Efectivo;30-68731043-4'));
      expect(lines[1], contains('"Compra; semanal ""grande"""'));
    });

    test('columnas personalizadas, orden y formatos configurables', () {
      final s = AppSettings.defaults().copyWith(
        dateFormat: 'yyyy-MM-dd',
        timeFormat: 'HH:mm:ss',
        decimalSeparator: '.',
        csvSeparator: ',',
        csvBom: false,
        customFields: const [CustomField(id: 'cf1', name: 'Proyecto')],
        columns: const [
          SheetColumn(id: '1', header: 'Monto', source: 'field:amount'),
          SheetColumn(id: '2', header: 'Día', source: 'field:date'),
          SheetColumn(id: '3', header: 'Hora', source: 'field:time'),
          SheetColumn(id: '4', header: 'Proyecto', source: 'custom:cf1'),
          SheetColumn(id: '5', header: 'Oculta', source: 'field:notes', enabled: false),
        ],
      );
      final csv = utf8.decode(ExportService(s).buildCsv(receipts));
      expect(csv.split('\r\n').take(2).toList(), [
        'Monto,Día,Hora,Proyecto',
        '15250.50,2026-11-14,18:42:07,Proyecto X',
      ]);
    });
  });

  group('XLSX', () {
    test('estructura, filtros, celdas numéricas y resumen', () {
      final bytes = ExportService(AppSettings.defaults()).buildXlsx(receipts, monthlySummary: true);
      final zip = ZipDecoder().decodeBytes(bytes);
      String file(String n) => utf8.decode(zip.findFile(n)!.readBytes()!);

      expect(zip.findFile('[Content_Types].xml'), isNotNull);
      final wb = file('xl/workbook.xml');
      expect(wb, contains('name="Comprobantes"'));
      expect(wb, contains('name="Resumen mensual"'));
      expect(wb, contains('_xlnm._FilterDatabase'));

      final sheet = file('xl/worksheets/sheet1.xml');
      expect(sheet, contains('<autoFilter ref="A1:L3"/>'));
      expect(sheet, contains('<pane ySplit="1"'));
      expect(sheet, contains('<cols>'));
      // Importe numérico (no texto) con formato de moneda.
      expect(sheet, contains('<c r="D2" s="4"><v>15250.5</v></c>'));
      // Fecha como número de serie de Excel con estilo de fecha: 14/11/2026 = 46340.
      expect(sheet, contains('<c r="A2" s="2"><v>46340</v></c>'));
      // Hora como fracción del día.
      expect(sheet, contains('<c r="B2" s="3"><v>0.7792'));

      final styles = file('xl/styles.xml');
      expect(styles, contains('formatCode="dd/mm/yyyy"'));
      expect(styles, contains('formatCode="hh:mm"'));

      final summary = file('xl/worksheets/sheet2.xml');
      expect(summary, contains('Octubre 2026'));
      expect(summary, contains('Noviembre 2026'));
      expect(summary, contains('Total general'));
    });

    test('nombres de columna Excel', () {
      expect(XlsxWriter.colName(0), 'A');
      expect(XlsxWriter.colName(25), 'Z');
      expect(XlsxWriter.colName(26), 'AA');
      expect(XlsxWriter.colName(701), 'ZZ');
    });

    test('escapa XML', () {
      expect(XlsxWriter.esc('a<b>&"c"'), 'a&lt;b&gt;&amp;&quot;c&quot;');
    });
  });
}
