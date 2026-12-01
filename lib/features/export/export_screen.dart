import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/platform/heavy.dart';
import '../../core/providers.dart';
import '../../models/expense_report_settings.dart';
import '../../models/receipt.dart';
import '../../models/receipt_filter.dart';
import '../../services/export/export_service.dart';
import '../../widgets/common.dart';
import '../settings/columns_screen.dart';
import '../settings/expense_report_screen.dart';
import 'report_preview_screen.dart';

enum _Range { selected, all, thisMonth, month, custom }

/// Exportación a Excel o CSV con los selectores nativos de guardar/compartir.
class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key, this.receiptIds});

  /// Comprobantes preseleccionados (desde historial o escaneo múltiple).
  final List<String>? receiptIds;

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  late _Range _range = widget.receiptIds != null ? _Range.selected : _Range.all;
  ExportFormat _format = ExportFormat.xlsx;
  late bool _summary = ref.read(settingsProvider).includeMonthlySummary;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTimeRange? _custom;
  bool _includePdf = true;
  Future<List<Receipt>>? _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final repo = ref.read(receiptRepositoryProvider);
    final now = DateTime.now();
    _future = switch (_range) {
      _Range.selected => repo.getByIds(widget.receiptIds ?? const []),
      _Range.all => repo.list(),
      _Range.thisMonth => repo.list(ReceiptFilter.month(now.year, now.month)),
      _Range.month => repo.list(ReceiptFilter.month(_month.year, _month.month)),
      _Range.custom =>
        _custom == null
            ? Future.value(const <Receipt>[])
            : repo.list(ReceiptFilter(from: _custom!.start, to: _custom!.end)),
    };
    setState(() {});
  }

  /// Período del informe según el rango elegido (null = se toma de los comprobantes).
  (DateTime?, DateTime?) _period() {
    final now = DateTime.now();
    return switch (_range) {
      _Range.thisMonth => (DateTime(now.year, now.month), DateTime(now.year, now.month + 1, 0)),
      _Range.month => (DateTime(_month.year, _month.month), DateTime(_month.year, _month.month + 1, 0)),
      _Range.custom => (_custom?.start, _custom?.end),
      _Range.selected || _Range.all => (null, null),
    };
  }

  Future<ExportFile> _build(List<Receipt> receipts) {
    final settings = ref.read(settingsProvider);
    final format = _format;
    final summary = _summary;
    final (from, to) = _period();
    // La generación corre aparte para no trabar la interfaz con muchos registros.
    return runHeavy(
      () => ExportService(settings).export(receipts, format, monthlySummary: summary, from: from, to: to),
    );
  }

  Future<void> _editReturnNumber() async {
    final s = ref.read(settingsProvider);
    final v = await textInputDialog(
      context,
      title: 'No. de devolución',
      label: 'Número',
      initial: s.report.returnNumber,
    );
    if (v == null) return;
    await ref.read(settingsProvider.notifier).save(s.copyWith(report: s.report.copyWith(returnNumber: v.trim())));
  }

  Future<void> _save(List<Receipt> receipts) async {
    try {
      final file = await runWithProgress(context, 'Generando archivo…', () => _build(receipts));
      final ok = await ref
          .read(fileOutputProvider)
          .saveAs(bytes: file.bytes, fileName: file.fileName, mimeType: file.mimeType);
      if (mounted && ok) showSnack(context, 'Archivo guardado: ${file.fileName}');
    } catch (e) {
      if (mounted) showSnack(context, 'No se pudo guardar: $e', error: true);
    }
  }

  Future<void> _share(List<Receipt> receipts, Rect? origin) async {
    try {
      final file = await runWithProgress(context, 'Generando archivo…', () => _build(receipts));
      await ref
          .read(fileOutputProvider)
          .share(
            bytes: file.bytes,
            fileName: file.fileName,
            mimeType: file.mimeType,
            subject: 'Comprobantes',
            origin: origin,
          );
    } catch (e) {
      if (mounted) showSnack(context, 'No se pudo compartir: $e', error: true);
    }
  }

  Future<void> _pickMonth() async {
    final now = DateTime.now();
    final months = [for (var i = 0; i < 36; i++) DateTime(now.year, now.month - i)];
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Elegir mes'),
        children: [
          SizedBox(
            width: 320,
            height: 400,
            child: ListView(
              children: [
                for (final m in months)
                  ListTile(title: Text(Formatters.monthLabel(m.year, m.month)), onTap: () => Navigator.pop(ctx, m)),
              ],
            ),
          ),
        ],
      ),
    );
    if (picked != null) {
      _month = picked;
      _range = _Range.month;
      _reload();
    }
  }

  Future<void> _pickRange() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 366)),
      initialDateRange: _custom,
    );
    if (r != null) {
      _custom = r;
      _range = _Range.custom;
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final fmt = ref.watch(formattersProvider);
    final t = Theme.of(context);
    final enabledCols = settings.columns.where((c) => c.enabled).length;
    // El informe de gastos sale igual en Excel (con formato) y en CSV (mismas celdas).
    final report = settings.csvLayout == CsvLayout.expenseReport;
    final blocked = !report && enabledCols == 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Exportar')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Comprobantes', style: t.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (widget.receiptIds != null)
                ChoiceChip(
                  label: Text('Seleccionados (${widget.receiptIds!.length})'),
                  selected: _range == _Range.selected,
                  onSelected: (_) {
                    _range = _Range.selected;
                    _reload();
                  },
                ),
              ChoiceChip(
                label: const Text('Todos'),
                selected: _range == _Range.all,
                onSelected: (_) {
                  _range = _Range.all;
                  _reload();
                },
              ),
              ChoiceChip(
                label: const Text('Este mes'),
                selected: _range == _Range.thisMonth,
                onSelected: (_) {
                  _range = _Range.thisMonth;
                  _reload();
                },
              ),
              ChoiceChip(
                label: Text(_range == _Range.month ? Formatters.monthLabel(_month.year, _month.month) : 'Elegir mes'),
                selected: _range == _Range.month,
                onSelected: (_) => _pickMonth(),
              ),
              ChoiceChip(
                label: Text(
                  _range == _Range.custom && _custom != null
                      ? '${fmt.date(_custom!.start)} – ${fmt.date(_custom!.end)}'
                      : 'Rango de fechas',
                ),
                selected: _range == _Range.custom,
                onSelected: (_) => _pickRange(),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Formato', style: t.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<ExportFormat>(
            segments: const [
              ButtonSegment(value: ExportFormat.xlsx, label: Text('Excel'), icon: Icon(Icons.grid_on)),
              ButtonSegment(value: ExportFormat.csv, label: Text('CSV'), icon: Icon(Icons.description_outlined)),
            ],
            selected: {_format},
            onSelectionChanged: (s) => setState(() => _format = s.first),
          ),
          const SizedBox(height: 8),
          ...[
            SegmentedButton<CsvLayout>(
              segments: const [
                ButtonSegment(
                  value: CsvLayout.expenseReport,
                  label: Text('Informe de gastos'),
                  icon: Icon(Icons.request_quote_outlined),
                ),
                ButtonSegment(value: CsvLayout.table, label: Text('Tabla'), icon: Icon(Icons.table_rows_outlined)),
              ],
              selected: {settings.csvLayout},
              onSelectionChanged: (v) =>
                  ref.read(settingsProvider.notifier).save(settings.copyWith(csvLayout: v.first)),
            ),
            const SizedBox(height: 8),
          ],
          if (report) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                settings.report.hasEmployeeData ? Icons.badge_outlined : Icons.warning_amber_rounded,
                color: settings.report.hasEmployeeData ? null : t.colorScheme.error,
              ),
              title: Text(
                settings.report.hasEmployeeData ? settings.report.employeeName : 'Faltan tus datos de empleado',
              ),
              subtitle: Text(
                settings.report.hasEmployeeData
                    ? [
                        settings.report.position,
                        settings.report.department,
                        if (settings.report.cuil.isNotEmpty) 'CUIL ${settings.report.cuil}',
                      ].where((e) => e.isNotEmpty).join(' · ')
                    : 'Planilla "viático y acomodación": nombre, CUIL, superior…',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpenseReportScreen())),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.tag),
              title: const Text('No. de devolución'),
              subtitle: Text(settings.report.returnNumber.isEmpty ? 'Sin número' : settings.report.returnNumber),
              trailing: const Icon(Icons.edit_outlined),
              onTap: _editReturnNumber,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('Incluir PDF de comprobantes'),
              subtitle: const Text('Un PDF con la foto de cada ticket, en el orden de la planilla'),
              value: _includePdf,
              onChanged: (v) => setState(() => _includePdf = v),
            ),
          ],
          if (_format == ExportFormat.xlsx && !report)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Incluir hoja de resumen mensual'),
              subtitle: const Text('Totales por mes, moneda y categoría'),
              value: _summary,
              onChanged: (v) => setState(() => _summary = v),
            )
          else if (_format == ExportFormat.csv)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.info_outline),
              title: Text(
                'Separador "${settings.csvSeparator == '\t' ? 'tabulación' : settings.csvSeparator}" · '
                'decimal "${settings.decimalSeparator}" · UTF-8${settings.csvBom ? ' con BOM' : ''}',
              ),
              subtitle: const Text('Se cambia en Configuración › Formatos'),
            ),
          if (!report)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.view_column_outlined),
              title: Text('$enabledCols columnas activas'),
              subtitle: Text(
                settings.columns.where((c) => c.enabled).map((c) => c.header).join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ColumnsScreen())),
            ),
          const Divider(height: 32),
          FutureBuilder<List<Receipt>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(
                  child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
                );
              }
              final list = snap.data ?? const <Receipt>[];
              final totals = <String, int>{};
              for (final r in list) {
                totals[r.currency] = (totals[r.currency] ?? 0) + (r.amountCents ?? 0);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${list.length} comprobante${list.length == 1 ? '' : 's'}', style: t.textTheme.titleLarge),
                  if (totals.isNotEmpty)
                    Text(
                      totals.entries.map((e) => fmt.money(e.value, currency: e.key)).join(' · '),
                      style: t.textTheme.bodyLarge?.copyWith(color: t.colorScheme.onSurfaceVariant),
                    ),
                  const SizedBox(height: 20),
                  if (report) ...[
                    FilledButton.icon(
                      onPressed: list.isEmpty
                          ? null
                          : () {
                              final (from, to) = _period();
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ReportPreviewScreen(
                                    receipts: list,
                                    from: from,
                                    to: to,
                                    format: _format,
                                    includePdf: _includePdf,
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.table_view_outlined),
                      label: const Text('Revisar planilla'),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Vas a ver la planilla completa, con lo que conviene revisar, y desde ahí la guardás o compartís.',
                      style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                    ),
                  ] else ...[
                    FilledButton.icon(
                      onPressed: list.isEmpty || blocked ? null : () => _save(list),
                      icon: const Icon(Icons.save_alt),
                      label: const Text('Guardar archivo'),
                    ),
                    const SizedBox(height: 12),
                    Builder(
                      builder: (bctx) {
                        return OutlinedButton.icon(
                          onPressed: list.isEmpty || blocked
                              ? null
                              : () {
                                  final box = bctx.findRenderObject() as RenderBox?;
                                  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
                                  _share(list, origin);
                                },
                          icon: const Icon(Icons.ios_share),
                          label: const Text('Compartir'),
                        );
                      },
                    ),
                  ],
                  if (blocked)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Activá al menos una columna para exportar.',
                        style: TextStyle(color: t.colorScheme.error),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
