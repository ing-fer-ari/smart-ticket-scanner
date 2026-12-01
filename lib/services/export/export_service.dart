import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../../core/formatters.dart';
import '../../models/app_settings.dart';
import '../../models/expense_report_settings.dart';
import '../../models/receipt.dart';
import '../../models/receipt_field.dart';
import '../ocr/amount_parser.dart';
import 'csv_writer.dart';
import 'expense_report.dart';
import 'xlsx_writer.dart';

enum ExportFormat {
  xlsx('Excel (.xlsx)', 'xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  csv('CSV (.csv)', 'csv', 'text/csv');

  const ExportFormat(this.label, this.extension, this.mimeType);
  final String label;
  final String extension;
  final String mimeType;
}

class ExportFile {
  const ExportFile({required this.bytes, required this.fileName, required this.mimeType});
  final Uint8List bytes;
  final String fileName;
  final String mimeType;
}

/// Convierte comprobantes en planillas según la configuración de columnas.
class ExportService {
  ExportService(this.settings);

  final AppSettings settings;

  static const monthNames = [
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

  List<SheetColumn> get columns => settings.columns.where((c) => c.enabled).toList();

  String fileName(ExportFormat f, [DateTime? now]) {
    final n = now ?? DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'comprobantes_${n.year}-${two(n.month)}-${two(n.day)}_${two(n.hour)}${two(n.minute)}.${f.extension}';
  }

  /// [from] y [to] son el período del informe de gastos (si faltan, se toman de los comprobantes).
  ExportFile export(
    List<Receipt> receipts,
    ExportFormat format, {
    bool? monthlySummary,
    DateTime? now,
    DateTime? from,
    DateTime? to,
  }) {
    if (format == ExportFormat.csv && settings.csvLayout == CsvLayout.expenseReport) {
      final report = ExpenseReport(settings, now: now);
      return ExportFile(
        bytes: report.csv(report.rows(receipts, from: from, to: to)),
        fileName: report.fileName(receipts, from: from, to: to),
        mimeType: format.mimeType,
      );
    }
    final bytes = switch (format) {
      ExportFormat.xlsx => buildXlsx(receipts, monthlySummary: monthlySummary ?? settings.includeMonthlySummary),
      ExportFormat.csv => buildCsv(receipts),
    };
    return ExportFile(bytes: bytes, fileName: fileName(format, now), mimeType: format.mimeType);
  }

  // -------------------------------------------------------------- valores
  String headerFor(SheetColumn c) {
    if (c.header.trim().isNotEmpty) return c.header;
    final f = c.field;
    if (f != null) return f.label;
    return settings.customFieldById(c.customFieldId ?? '')?.name ?? 'Columna';
  }

  String _fmtDate(DateTime d) => DateFormat(settings.dateFormat).format(d);

  String _fmtTime(String hms) {
    final t = Formatters.parseTime(hms);
    if (t == null) return hms;
    return DateFormat(settings.timeFormat).format(t);
  }

  String _fmtAmountCsv(int cents) =>
      Formatters.formatNumber(cents / 100, decimalSeparator: settings.decimalSeparator, thousandsSeparator: '');

  /// Valor textual para CSV.
  String textValue(Receipt r, SheetColumn c) {
    final f = c.field;
    if (f != null) {
      switch (f) {
        case ReceiptField.date:
          return r.date == null ? '' : _fmtDate(r.date!);
        case ReceiptField.time:
          return r.time == null ? '' : _fmtTime(r.time!);
        case ReceiptField.merchant:
          return r.merchant;
        case ReceiptField.amount:
          return r.amountCents == null ? '' : _fmtAmountCsv(r.amountCents!);
        case ReceiptField.currency:
          return r.currency;
        case ReceiptField.category:
          return r.category ?? '';
        case ReceiptField.paymentMethod:
          return r.paymentMethod ?? '';
        case ReceiptField.cuit:
          return r.cuit ?? '';
        case ReceiptField.receiptNumber:
          return r.receiptNumber ?? '';
        case ReceiptField.receiptType:
          return r.receiptType ?? '';
        case ReceiptField.vat:
          return r.vatCents == null ? '' : _fmtAmountCsv(r.vatCents!);
        case ReceiptField.notes:
          return r.notes ?? '';
        case ReceiptField.createdAt:
          return '${_fmtDate(r.createdAt)} ${DateFormat(settings.timeFormat).format(r.createdAt)}';
        case ReceiptField.id:
          return r.id;
        case ReceiptField.imageFile:
          return r.imageFile ?? '';
      }
    }
    final cf = settings.customFieldById(c.customFieldId ?? '');
    final raw = r.customValues[c.customFieldId] ?? '';
    if (cf == null || raw.isEmpty) return raw;
    switch (cf.type) {
      case CustomFieldType.number:
        final cents = AmountParser.parseToCents(raw);
        return cents == null ? raw : _fmtAmountCsv(cents);
      case CustomFieldType.date:
        final d = DateTime.tryParse(raw);
        return d == null ? raw : _fmtDate(d);
      case CustomFieldType.text:
        return raw;
    }
  }

  /// Celda tipada para Excel.
  XlsxCell cellValue(Receipt r, SheetColumn c) {
    final f = c.field;
    if (f != null) {
      switch (f) {
        case ReceiptField.date:
          return r.date == null ? const XEmpty() : XDate(r.date!);
        case ReceiptField.time:
          final t = Formatters.parseTime(r.time);
          return t == null ? const XEmpty() : XTime(t.hour, t.minute, t.second);
        case ReceiptField.amount:
          return r.amountCents == null ? const XEmpty() : XNumber(r.amountCents! / 100);
        case ReceiptField.vat:
          return r.vatCents == null ? const XEmpty() : XNumber(r.vatCents! / 100);
        case ReceiptField.createdAt:
          return XText('${_fmtDate(r.createdAt)} ${DateFormat('HH:mm').format(r.createdAt)}');
        default:
          return XText(textValue(r, c));
      }
    }
    final cf = settings.customFieldById(c.customFieldId ?? '');
    final raw = r.customValues[c.customFieldId] ?? '';
    if (cf != null && raw.isNotEmpty) {
      if (cf.type == CustomFieldType.number) {
        final cents = AmountParser.parseToCents(raw);
        if (cents != null) return XNumber(cents / 100);
      } else if (cf.type == CustomFieldType.date) {
        final d = DateTime.tryParse(raw);
        if (d != null) return XDate(d);
      }
    }
    return XText(raw);
  }

  // ------------------------------------------------------------------ CSV
  Uint8List buildCsv(List<Receipt> receipts) {
    final cols = columns;
    final rows = <List<String>>[
      cols.map(headerFor).toList(),
      for (final r in receipts) cols.map((c) => textValue(r, c)).toList(),
    ];
    return CsvWriter(separator: settings.csvSeparator, bom: settings.csvBom).build(rows);
  }

  // ----------------------------------------------------------------- XLSX
  Uint8List buildXlsx(List<Receipt> receipts, {bool monthlySummary = true}) {
    final cols = columns;
    final rows = <List<XlsxCell>>[
      cols.map((c) => XText(headerFor(c), style: XlsxStyle.header)).toList(),
      for (final r in receipts) cols.map((c) => cellValue(r, c)).toList(),
    ];
    final sheets = [XlsxSheet(name: 'Comprobantes', rows: rows)];
    if (monthlySummary) {
      sheets.add(XlsxSheet(name: 'Resumen mensual', rows: summaryRows(receipts), autoFilter: false));
    }
    final writer = XlsxWriter(
      dateFormat: XlsxWriter.excelDateFormat(settings.dateFormat),
      timeFormat: XlsxWriter.excelTimeFormat(settings.timeFormat),
    );
    return writer.build(sheets);
  }

  /// Resumen por mes y moneda, y desglose por categoría.
  List<List<XlsxCell>> summaryRows(List<Receipt> receipts) {
    final byMonth = <String, _Agg>{};
    final byMonthCat = <String, _Agg>{};
    for (final r in receipts) {
      final d = r.date ?? r.createdAt;
      final key = '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}|${r.currency}';
      byMonth.putIfAbsent(key, _Agg.new).add(r);
      final catKey = '$key|${r.category ?? 'Sin categoría'}';
      byMonthCat.putIfAbsent(catKey, _Agg.new).add(r);
    }
    String label(String ym) {
      final p = ym.split('-');
      return '${monthNames[int.parse(p[1]) - 1]} ${p[0]}';
    }

    const h = XlsxStyle.header;
    final rows = <List<XlsxCell>>[
      const [
        XText('Mes', style: h),
        XText('Moneda', style: h),
        XText('Cantidad', style: h),
        XText('Total', style: h),
        XText('Promedio', style: h),
        XText('IVA', style: h),
      ],
    ];
    final keys = byMonth.keys.toList()..sort();
    final totals = <String, _Agg>{};
    for (final k in keys) {
      final parts = k.split('|');
      final a = byMonth[k]!;
      totals.putIfAbsent(parts[1], _Agg.new).merge(a);
      rows.add([
        XText(label(parts[0])),
        XText(parts[1]),
        XNumber(a.count, style: XlsxStyle.integer),
        XNumber(a.cents / 100),
        XNumber(a.count == 0 ? 0 : a.cents / 100 / a.count),
        XNumber(a.vatCents / 100),
      ]);
    }
    for (final e in totals.entries) {
      rows.add([
        const XText('Total general', style: XlsxStyle.bold),
        XText(e.key, style: XlsxStyle.bold),
        XNumber(e.value.count, style: XlsxStyle.integer),
        XNumber(e.value.cents / 100, style: XlsxStyle.boldMoney),
        XNumber(e.value.count == 0 ? 0 : e.value.cents / 100 / e.value.count, style: XlsxStyle.boldMoney),
        XNumber(e.value.vatCents / 100, style: XlsxStyle.boldMoney),
      ]);
    }
    rows.add(const []);
    rows.add(const [
      XText('Mes', style: h),
      XText('Moneda', style: h),
      XText('Categoría', style: h),
      XText('Cantidad', style: h),
      XText('Total', style: h),
    ]);
    final catKeys = byMonthCat.keys.toList()..sort();
    for (final k in catKeys) {
      final p = k.split('|');
      final a = byMonthCat[k]!;
      rows.add([
        XText(label(p[0])),
        XText(p[1]),
        XText(p[2]),
        XNumber(a.count, style: XlsxStyle.integer),
        XNumber(a.cents / 100),
      ]);
    }
    return rows;
  }
}

class _Agg {
  int count = 0;
  int cents = 0;
  int vatCents = 0;

  void add(Receipt r) {
    count++;
    cents += r.amountCents ?? 0;
    vatCents += r.vatCents ?? 0;
  }

  void merge(_Agg o) {
    count += o.count;
    cents += o.cents;
    vatCents += o.vatCents;
  }
}
