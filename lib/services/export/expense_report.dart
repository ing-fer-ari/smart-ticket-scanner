import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../../core/formatters.dart';
import '../../models/app_settings.dart';
import '../../models/expense_report_settings.dart';
import '../../models/receipt.dart';
import '../ocr/amount_parser.dart';
import '../ocr/text_normalizer.dart';
import 'csv_writer.dart';

/// Algo para revisar en la planilla antes de enviarla. [row] y [col] son 0-based (null = general).
class ReportIssue {
  const ReportIssue(this.message, {this.row, this.col});
  final String message;
  final int? row;
  final int? col;

  /// Referencia estilo Excel (por ejemplo "K12" o "fila 12").
  String get ref => row == null
      ? ''
      : col == null
      ? 'fila ${row! + 1}'
      : '${String.fromCharCode(65 + col!)}${row! + 1}';
}

/// Informe de gastos "viático y acomodación" con la misma disposición de celdas que la
/// planilla de Excel de la empresa (columnas A–L, encabezados en la fila 11, datos desde la 12,
/// totales en la 33 si entran 21 comprobantes, y firmas debajo).
class ExpenseReport {
  ExpenseReport(this.settings, {DateTime? now}) : now = now ?? DateTime.now();

  final AppSettings settings;
  final DateTime now;

  static const columnCount = 12; // A–L
  static const headerRow = 11;
  static const firstDataRow = 12;

  /// Filas de datos de la planilla original (12 a 32).
  static const minDataRows = 21;

  static const headers = [
    'fecha',
    'cuenta (uso int. Adm)',
    'item',
    'acomodación/fecha In/Out',
    'viático/Km (desde/hacia)',
    'comida',
    'Otro',
    'observaciones',
    'Moneda',
    'tipo de cambio',
    'Pesos',
    'Total',
  ];

  static const _months = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];
  static const _monthAbbr = ['ENE', 'FEB', 'MAR', 'ABR', 'MAY', 'JUN', 'JUL', 'AGO', 'SEP', 'OCT', 'NOV', 'DIC'];

  /// Moneda que va en la columna "Pesos".
  static const localCurrency = 'ARS';

  static final _date = DateFormat('dd/MM/yyyy');

  ExpenseReportSettings get _r => settings.report;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
  static DateTime _dateOf(Receipt r) => r.date ?? r.createdAt;

  /// Período del informe: el indicado o, si falta, el de las fechas de los comprobantes.
  (DateTime, DateTime) period(List<Receipt> receipts, {DateTime? from, DateTime? to}) {
    final dates = receipts.map(_dateOf).toList()..sort();
    final start = from ?? (dates.isEmpty ? now : dates.first);
    final end = to ?? (dates.isEmpty ? now : dates.last);
    return (_day(start), _day(end));
  }

  String _monthsLabel(DateTime from, DateTime to) {
    final a = _months[from.month - 1];
    final b = _months[to.month - 1];
    return a == b && from.year == to.year ? a : '$a - $b';
  }

  String _amount(int cents) =>
      Formatters.formatNumber(cents / 100, decimalSeparator: settings.decimalSeparator, thousandsSeparator: '');

  /// Nombre de archivo al estilo `AJF_JUN_2026_GASTOS.csv`.
  String fileName(List<Receipt> receipts, {DateTime? from, DateTime? to}) {
    final (start, _) = period(receipts, from: from, to: to);
    final prefix = _r.filePrefix.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    final base = '${_monthAbbr[start.month - 1]}_${start.year}_GASTOS.csv';
    return prefix.isEmpty ? base : '${prefix}_$base';
  }

  /// Texto de la columna "item": el rubro del comprobante (por ejemplo "Combustible").
  /// En gastronomía se usa la comida según la hora del ticket (Desayuno, Almuerzo, Merienda, Cena),
  /// como en la planilla. Sin rubro, queda el nombre del comercio.
  static String itemFor(Receipt r) {
    final category = (r.category ?? '').trim();
    if (category.isEmpty) return r.merchant;
    if (TextNormalizer.upper(category).contains('GASTRON')) {
      final t = Formatters.parseTime(r.time);
      if (t != null) {
        final minutes = t.hour * 60 + t.minute;
        if (minutes >= 5 * 60 && minutes < 11 * 60) return 'Desayuno';
        if (minutes >= 11 * 60 && minutes < 16 * 60) return 'Almuerzo';
        if (minutes >= 16 * 60 && minutes < 19 * 60 + 30) return 'Merienda';
        return 'Cena';
      }
    }
    return category;
  }

  /// Orden de las filas de datos: por fecha, estable (a igual fecha se respeta el orden recibido).
  static List<Receipt> sortedReceipts(List<Receipt> receipts) {
    final indexed = [for (var i = 0; i < receipts.length; i++) (i, receipts[i])]
      ..sort((a, b) {
        final c = _dateOf(a.$2).compareTo(_dateOf(b.$2));
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
    return [for (final e in indexed) e.$2];
  }

  /// Controles automáticos antes de enviar la planilla.
  List<ReportIssue> issues(List<Receipt> receipts, {DateTime? from, DateTime? to}) {
    final (start, end) = period(receipts, from: from, to: to);
    final out = <ReportIssue>[];
    if (!_r.hasEmployeeData) {
      out.add(const ReportIssue('Faltan los datos del empleado (nombre, CUIL…)', row: 7, col: 1));
    } else if (_r.cuil.trim().isEmpty) {
      out.add(const ReportIssue('Falta el No. CUIL', row: 7, col: 9));
    }
    if (_r.returnNumber.trim().isEmpty) out.add(const ReportIssue('Falta el No. de devolución', row: 5, col: 5));
    final sorted = sortedReceipts(receipts);
    for (var i = 0; i < sorted.length; i++) {
      final r = sorted[i];
      final row = firstDataRow - 1 + i;
      final d = _day(_dateOf(r));
      if (d.isBefore(start) || d.isAfter(end)) {
        out.add(ReportIssue('Fecha ${_date.format(d)} fuera del período del informe', row: row, col: 0));
      }
      if ((r.category ?? '').trim().isEmpty) {
        out.add(ReportIssue('Sin rubro: el item queda con el nombre del comercio', row: row, col: 2));
      } else if (_r.columnFor(r.category) == ExpenseColumn.none) {
        out.add(ReportIssue('Rubro "${r.category}" sin columna marcada', row: row, col: 4));
      }
      if ((r.paymentMethod ?? '').trim().isEmpty) out.add(ReportIssue('Sin medio de pago (Moneda)', row: row, col: 8));
      if (r.amountCents == null) {
        out.add(ReportIssue('Sin importe', row: row, col: 10));
      } else if (r.currency != localCurrency) {
        out.add(ReportIssue('Importe en ${r.currency}: completá tipo de cambio y Pesos', row: row, col: 10));
      }
    }
    return out;
  }

  /// Fila de totales (0-based): la anteúltima.
  static int totalRowIndex(List<List<String>> rows) => rows.length - 2;

  /// Vuelve a sumar la columna "Pesos" (K) de las filas de datos y escribe el total.
  static void recomputeTotal(List<List<String>> rows, {required String decimalSeparator}) {
    final totalRow = totalRowIndex(rows);
    var cents = 0;
    for (var i = headerRow; i < totalRow; i++) {
      cents += AmountParser.parseToCents(rows[i][10]) ?? 0;
    }
    rows[totalRow][10] = Formatters.formatNumber(
      cents / 100,
      decimalSeparator: decimalSeparator,
      thousandsSeparator: '',
    );
  }

  /// CSV de las filas (eventualmente editadas a mano).
  Uint8List csv(List<List<String>> rows) =>
      CsvWriter(separator: settings.csvSeparator, bom: settings.csvBom).build(rows);

  /// Todas las filas, cada una con [columnCount] celdas.
  List<List<String>> rows(List<Receipt> receipts, {DateTime? from, DateTime? to}) {
    final (start, end) = period(receipts, from: from, to: to);
    final out = <List<String>>[];
    void row(Map<int, String> cells) {
      out.add([for (var c = 0; c < columnCount; c++) cells[c] ?? '']);
    }

    // A=0 B=1 C=2 D=3 E=4 F=5 G=6 H=7 I=8 J=9 K=10 L=11
    row({10: 'Fecha:${_date.format(now)}'}); // 1
    row({2: 'viático y acomodación: Gastos ${_monthsLabel(start, end)}'}); // 2
    row({8: 'para uso interno'}); // 3
    row({}); // 4
    row({
      0: 'uso',
      1: 'devolución de expensas',
      4: 'No. de devolución:',
      8: 'periodo de reporte:',
      9: _date.format(start),
    }); // 5
    row({1: 'viático y acomodación', 5: _r.returnNumber, 9: _date.format(end)}); // 6
    row({0: 'empleado'}); // 7
    row({0: 'nombre', 1: _r.employeeName, 4: 'posición', 5: _r.position, 8: 'No. CUIL', 9: _r.cuil}); // 8
    row({
      0: 'Department',
      1: _r.department,
      4: 'Superior',
      5: _r.supervisor,
      8: 'No. empleado',
      9: _r.employeeNumber,
    }); // 9
    row({}); // 10
    out.add(List.of(headers)); // 11

    final sorted = sortedReceipts(receipts);
    var totalCents = 0;
    for (final r in sorted) {
      final cells = <int, String>{
        0: _date.format(_dateOf(r)),
        2: itemFor(r),
        7: (r.notes ?? '').trim().isNotEmpty ? r.notes!.trim() : r.merchant,
        8: r.paymentMethod ?? '',
      };
      final mark = switch (_r.columnFor(r.category)) {
        ExpenseColumn.travel => 4,
        ExpenseColumn.meals => 5,
        ExpenseColumn.other => 6,
        ExpenseColumn.none => null,
      };
      if (mark != null) cells[mark] = 'x';
      final cents = r.amountCents;
      if (cents != null) {
        if (r.currency == localCurrency) {
          cells[10] = _amount(cents);
          totalCents += cents;
        } else {
          // Sin tipo de cambio conocido: el importe queda en "Total" con su moneda y "Pesos" vacío.
          cells[11] = '${r.currency} ${_amount(cents)}';
        }
      }
      row(cells);
    }
    for (var i = sorted.length; i < minDataRows; i++) {
      row({});
    }
    // Como en la planilla: I33 y J33 quedan en cero y K33 suma la columna "Pesos".
    row({8: _amount(0), 9: _amount(0), 10: _amount(totalCents)}); // totales (fila 33 con hasta 21 comprobantes)
    row({0: 'firma empleado:', 2: 'Firma aprobado:', 4: 'notas: ', 8: 'total viáticos & acomodación'});
    return out;
  }
}
