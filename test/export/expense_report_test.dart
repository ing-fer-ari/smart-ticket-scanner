import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_ticket_scanner/models/app_settings.dart';
import 'package:smart_ticket_scanner/models/expense_report_settings.dart';
import 'package:smart_ticket_scanner/models/receipt.dart';
import 'package:smart_ticket_scanner/services/export/expense_report.dart';
import 'package:smart_ticket_scanner/services/export/export_service.dart';

Receipt _r(
  String id,
  DateTime date,
  String merchant,
  int cents, {
  String? category,
  String payment = 'TC CORPO',
  String currency = 'ARS',
  String? notes,
  String? time,
}) => Receipt(
  id: id,
  date: date,
  time: time,
  merchant: merchant,
  amountCents: cents,
  currency: currency,
  category: category,
  paymentMethod: payment,
  notes: notes,
  createdAt: date,
  updatedAt: date,
);

void main() {
  final settings = AppSettings.defaults().copyWith(
    report: const ExpenseReportSettings(
      employeeName: 'Juan Pérez',
      position: 'FSE',
      cuil: '20-12345678-6',
      department: 'Servicio Tecnico',
      supervisor: 'María Gómez',
      employeeNumber: '8',
      returnNumber: '26',
      filePrefix: 'JPZ',
      categoryColumns: {'Servicios': 'ninguna'},
    ),
  );
  final now = DateTime(2026, 7, 6);
  final receipts = [
    _r('1', DateTime(2026, 6, 23), 'Vuelo NQN', 36675116, category: 'Viajes', notes: 'Entregada a Olga'),
    _r('2', DateTime(2026, 6, 23), 'Café Martínez', 2450000, category: 'Gastronomía', time: '08:40:00'),
    _r('3', DateTime(2026, 6, 1), 'Prepaga', 54789913, category: 'Farmacia y salud'),
    _r('4', DateTime(2026, 6, 25), 'Hotel Neuquén', 9000000, category: 'Alojamiento'),
    _r('5', DateTime(2026, 6, 26), 'Cochera', 17000000, category: 'Servicios', payment: 'Efectivo'),
    _r('6', DateTime(2026, 6, 27), 'Taxi', 2500, category: 'Transporte', currency: 'USD'),
  ];

  // Celda por referencia de Excel (por ejemplo "K33").
  String cell(List<List<String>> rows, String ref) {
    final m = RegExp(r'^([A-L])(\d+)$').firstMatch(ref)!;
    return rows[int.parse(m.group(2)!) - 1][m.group(1)!.codeUnitAt(0) - 65];
  }

  group('Informe de gastos (planilla viático y acomodación)', () {
    final report = ExpenseReport(settings, now: now);
    final rows = report.rows(receipts, from: DateTime(2026, 6, 1), to: DateTime(2026, 6, 30));

    test('encabezado en las mismas celdas que la planilla original', () {
      expect(rows.every((r) => r.length == 12), isTrue);
      expect(cell(rows, 'K1'), 'Fecha:06/07/2026');
      expect(cell(rows, 'C2'), 'viático y acomodación: Gastos Junio');
      expect(cell(rows, 'I3'), 'para uso interno');
      expect(cell(rows, 'A5'), 'uso');
      expect(cell(rows, 'B5'), 'devolución de expensas');
      expect(cell(rows, 'E5'), 'No. de devolución:');
      expect(cell(rows, 'I5'), 'periodo de reporte:');
      expect(cell(rows, 'J5'), '01/06/2026');
      expect(cell(rows, 'B6'), 'viático y acomodación');
      expect(cell(rows, 'F6'), '26');
      expect(cell(rows, 'J6'), '30/06/2026');
      expect(cell(rows, 'A7'), 'empleado');
      expect(
        [cell(rows, 'A8'), cell(rows, 'B8'), cell(rows, 'E8'), cell(rows, 'F8'), cell(rows, 'I8'), cell(rows, 'J8')],
        ['nombre', 'Juan Pérez', 'posición', 'FSE', 'No. CUIL', '20-12345678-6'],
      );
      expect(
        [cell(rows, 'A9'), cell(rows, 'B9'), cell(rows, 'E9'), cell(rows, 'F9'), cell(rows, 'I9'), cell(rows, 'J9')],
        ['Department', 'Servicio Tecnico', 'Superior', 'María Gómez', 'No. empleado', '8'],
      );
      expect(rows[10], ExpenseReport.headers);
      expect(cell(rows, 'A11'), 'fecha');
      expect(cell(rows, 'K11'), 'Pesos');
    });

    test('filas de datos ordenadas por fecha con la "x" en la columna de la categoría', () {
      // Fila 12: Prepaga (1/6) → item = rubro, comercio en observaciones, Otro (G).
      expect(cell(rows, 'A12'), '01/06/2026');
      expect(cell(rows, 'C12'), 'Farmacia y salud');
      expect(cell(rows, 'H12'), 'Prepaga');
      expect(cell(rows, 'G12'), 'x');
      expect(cell(rows, 'I12'), 'TC CORPO');
      expect(cell(rows, 'K12'), '547899,13');
      // Fila 13: Vuelo (23/6) → viático (E); la nota del usuario va en observaciones.
      expect(cell(rows, 'C13'), 'Viajes');
      expect(cell(rows, 'E13'), 'x');
      expect(cell(rows, 'H13'), 'Entregada a Olga');
      expect(cell(rows, 'K13'), '366751,16');
      // Fila 14: gastronomía a las 8:40 → "Desayuno", comida (F).
      expect(cell(rows, 'C14'), 'Desayuno');
      expect(cell(rows, 'H14'), 'Café Martínez');
      expect(cell(rows, 'F14'), 'x');
      // Fila 15: Hotel → Otro (G); Acomodación (D) siempre queda vacía.
      expect(cell(rows, 'C15'), 'Alojamiento');
      expect(cell(rows, 'G15'), 'x');
      expect([for (var r = 11; r < rows.length; r++) rows[r][3]].every((v) => v.isEmpty), isTrue);
      // Fila 16: Cochera, categoría configurada "sin marcar", efectivo.
      expect(rows[15].sublist(3, 7), ['', '', '', '']);
      expect(cell(rows, 'I16'), 'Efectivo');
      // Fila 17: moneda extranjera → sin "Pesos", importe en "Total".
      expect(cell(rows, 'K17'), '');
      expect(cell(rows, 'L17'), 'USD 25,00');
    });

    test('totales en la fila 33 y firmas en la 34', () {
      expect(rows.length, 34);
      expect(cell(rows, 'K33'), '1199150,29');
      expect(cell(rows, 'A34'), 'firma empleado:');
      expect(cell(rows, 'C34'), 'Firma aprobado:');
      expect(cell(rows, 'E34'), 'notas: ');
      expect(cell(rows, 'I34'), 'total viáticos & acomodación');
    });

    test('más de 21 comprobantes agrega filas antes del total', () {
      final many = [for (var i = 0; i < 25; i++) _r('$i', DateTime(2026, 6, 1 + i), 'Item $i', 100)];
      final r = ExpenseReport(settings, now: now).rows(many);
      expect(r.length, 11 + 25 + 2);
      expect(r[r.length - 2][10], '25,00');
    });

    test('período tomado de los comprobantes y nombre de archivo como AJF_JUN_2026_GASTOS.csv', () {
      final r = report.rows(receipts);
      expect(cell(r, 'J5'), '01/06/2026');
      expect(cell(r, 'J6'), '27/06/2026');
      expect(report.fileName(receipts), 'JPZ_JUN_2026_GASTOS.csv');
      final noPrefix = ExpenseReport(
        settings.copyWith(report: settings.report.copyWith(filePrefix: '')),
        now: now,
      );
      expect(noPrefix.fileName(receipts), 'JUN_2026_GASTOS.csv');
      expect(
        cell(report.rows([_r('x', DateTime(2026, 6, 30), 'a', 1), _r('y', DateTime(2026, 7, 2), 'b', 1)]), 'C2'),
        'viático y acomodación: Gastos Junio - Julio',
      );
    });
  });

  group('Revisión antes de enviar', () {
    test('controles automáticos con referencia de celda', () {
      final report = ExpenseReport(
        settings.copyWith(report: settings.report.copyWith(returnNumber: '')),
        now: now,
      );
      final issues = report.issues(
        [...receipts, Receipt(id: 'z', date: DateTime(2026, 7, 2), merchant: '', createdAt: now, updatedAt: now)],
        from: DateTime(2026, 6, 1),
        to: DateTime(2026, 6, 30),
      );
      final byRef = {for (final i in issues) '${i.ref}|${i.message}'};
      expect(byRef, contains('F6|Falta el No. de devolución'));
      // Fila 16: Cochera con categoría "sin marcar".
      expect(byRef, contains('E16|Rubro "Servicios" sin columna marcada'));
      // Fila 17: taxi en USD.
      expect(byRef, contains('K17|Importe en USD: completá tipo de cambio y Pesos'));
      // Fila 18: fuera del período, sin rubro, sin medio de pago y sin importe.
      expect(byRef, contains('A18|Fecha 02/07/2026 fuera del período del informe'));
      expect(byRef, contains('C18|Sin rubro: el item queda con el nombre del comercio'));
      expect(byRef, contains('I18|Sin medio de pago (Moneda)'));
      expect(byRef, contains('K18|Sin importe'));
      expect(issues.where((i) => i.row != null && i.row! < 11 && i.row! > 5), isEmpty); // datos del empleado completos
    });

    test('sin datos del empleado se avisa', () {
      final issues = ExpenseReport(AppSettings.defaults(), now: now).issues(receipts);
      expect(issues.first.message, startsWith('Faltan los datos del empleado'));
      expect(issues.first.ref, 'B8');
    });

    test('al editar Pesos a mano se recalcula el total', () {
      final report = ExpenseReport(settings, now: now);
      final rows = report.rows(receipts, from: DateTime(2026, 6, 1), to: DateTime(2026, 6, 30));
      rows[16][10] = '30000,00'; // K17: el taxi en USD convertido a mano
      rows[20][10] = '1.500,50'; // K21: una fila vacía completada a mano
      ExpenseReport.recomputeTotal(rows, decimalSeparator: ',');
      expect(rows[ExpenseReport.totalRowIndex(rows)][10], '1230650,79');
      final csv = utf8.decode(report.csv(rows).sublist(3)).split('\r\n');
      expect(csv[16].split(';')[10], '30000,00');
    });
  });

  test('ExportService genera el informe como CSV por defecto', () {
    final file = ExportService(settings).export(receipts, ExportFormat.csv, now: now);
    expect(file.fileName, 'JPZ_JUN_2026_GASTOS.csv');
    expect(file.bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]); // BOM UTF-8 para Excel
    final lines = utf8.decode(file.bytes.sublist(3)).split('\r\n');
    expect(lines[0], ';;;;;;;;;;Fecha:06/07/2026;');
    expect(lines[10], ExpenseReport.headers.join(';'));

    final table = ExportService(
      settings.copyWith(csvLayout: CsvLayout.table),
    ).export(receipts, ExportFormat.csv, now: now);
    expect(table.fileName, startsWith('comprobantes_'));
  });

  test('columna sugerida por nombre de categoría', () {
    expect(ExpenseReportSettings.guessColumn('Alojamiento'), ExpenseColumn.other);
    expect(ExpenseReportSettings.guessColumn('Peajes'), ExpenseColumn.travel);
    expect(ExpenseReportSettings.guessColumn('Combustible'), ExpenseColumn.travel);
    expect(ExpenseReportSettings.guessColumn('Estacionamiento'), ExpenseColumn.travel);
    expect(ExpenseReportSettings.guessColumn('Gastronomía'), ExpenseColumn.meals);
    expect(ExpenseReportSettings.guessColumn('Tecnología'), ExpenseColumn.other);
    expect(const ExpenseReportSettings().columnFor(null), ExpenseColumn.none);
  });

  test('la configuración del informe sobrevive a JSON', () {
    final back = AppSettings.fromJson(jsonDecode(jsonEncode(settings.toJson())) as Map<String, Object?>);
    expect(back.report.employeeName, 'Juan Pérez');
    expect(back.report.categoryColumns, {'Servicios': 'ninguna'});
    expect(back.csvLayout, CsvLayout.expenseReport);
  });
}
