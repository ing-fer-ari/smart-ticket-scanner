import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/heavy.dart';
import '../../core/providers.dart';
import '../../models/receipt.dart';
import '../../services/export/expense_report.dart';
import '../../services/export/export_service.dart';
import '../../services/export/report_xlsx.dart';
import '../../services/export/file_output_service.dart';
import '../../services/export/receipts_pdf.dart';
import '../../widgets/common.dart';
import 'report_sheet_view.dart';

/// Vista de la planilla del informe de gastos tal como se va a guardar, con controles
/// automáticos y edición manual de celdas antes de guardarla o compartirla.
class ReportPreviewScreen extends ConsumerStatefulWidget {
  const ReportPreviewScreen({
    super.key,
    required this.receipts,
    this.from,
    this.to,
    this.format = ExportFormat.csv,
    this.includePdf = true,
  });

  final List<Receipt> receipts;
  final DateTime? from;
  final DateTime? to;

  /// Archivo de la planilla: Excel idéntico al de la empresa o CSV con las mismas celdas.
  final ExportFormat format;

  /// Además de la planilla, guardar o compartir el PDF con las fotos de los comprobantes.
  final bool includePdf;

  @override
  ConsumerState<ReportPreviewScreen> createState() => _ReportPreviewScreenState();
}

class _ReportPreviewScreenState extends ConsumerState<ReportPreviewScreen> {
  late final ExpenseReport _report = ExpenseReport(ref.read(settingsProvider));
  late final List<List<String>> _original = _report.rows(widget.receipts, from: widget.from, to: widget.to);
  late List<List<String>> _rows = _copy(_original);
  late final List<ReportIssue> _issues = _report.issues(widget.receipts, from: widget.from, to: widget.to);
  late final String _csvName = _report.fileName(widget.receipts, from: widget.from, to: widget.to);
  late final String _fileName = _xlsx ? '${_csvName.substring(0, _csvName.length - 4)}.xlsx' : _csvName;
  bool get _xlsx => widget.format == ExportFormat.xlsx;
  String get _mime => _xlsx ? ReportXlsx.mimeType : 'text/csv';
  final _edited = <(int, int)>{};
  bool _totalEditedByHand = false;
  bool _showIssues = true;

  late final List<Receipt> _sorted = ExpenseReport.sortedReceipts(widget.receipts);
  late final String _pdfName = ReceiptsPdf.fileNameFor(_csvName);
  Future<List<Uint8List?>>? _images;
  Uint8List? _logo;
  Future<Uint8List>? _pdfFuture;
  Uint8List? _pdf;
  int _pdfVersion = 0;

  @override
  void initState() {
    super.initState();
    if (widget.includePdf) {
      _images = _loadImages();
      _rebuildPdf();
    }
  }

  /// Fotos de los comprobantes en el orden de las filas (la procesada o, si falta, la original).
  Future<List<Uint8List?>> _loadImages() async {
    final storage = ref.read(imageStorageProvider);
    await _loadLogo();
    final out = <Uint8List?>[];
    for (final r in _sorted) {
      Uint8List? bytes;
      try {
        bytes = await storage.read(storage.imagePath(r.processedImageFile));
        bytes ??= await storage.read(storage.imagePath(r.imageFile));
      } catch (_) {}
      out.add(bytes == null ? null : await _compact(bytes));
    }
    return out;
  }

  static Future<Uint8List?> _compact(Uint8List bytes) async {
    try {
      return await runHeavy(() => ReceiptsPdf.compactImage(bytes));
    } catch (_) {
      return null;
    }
  }

  /// Arma el PDF en segundo plano con las filas actuales, para que guardar y compartir sean
  /// inmediatos (en el iPhone, compartir tiene que salir enseguida después del toque).
  void _rebuildPdf() {
    final images = _images;
    if (images == null) return;
    final version = ++_pdfVersion;
    _pdf = null;
    final rows = _copy(_rows);
    final f = images.then((imgs) => ReceiptsPdf.build(rows: rows, sortedReceipts: _sorted, images: imgs, logo: _logo));
    _pdfFuture = f;
    f.then((b) {
      if (version == _pdfVersion) _pdf = b;
    }, onError: (Object _) {});
  }

  /// El PDF listo. Si todavía se está armando, espera con un indicador y avisa que esperó.
  Future<(Uint8List, bool)> _readyPdf() async {
    final ready = _pdf;
    if (ready != null) return (ready, false);
    final b = await runWithProgress(context, 'Armando el PDF de comprobantes…', () => _pdfFuture!);
    return (b, true);
  }

  static List<List<String>> _copy(List<List<String>> rows) => [for (final r in rows) List.of(r)];

  /// Un aviso se da por corregido cuando se editó a mano su celda.
  bool _isFixed(ReportIssue i) => i.row != null && _edited.contains((i.row!, i.col ?? 0));

  bool _isDataRow(int r) => r >= ExpenseReport.headerRow && r < ExpenseReport.totalRowIndex(_rows);

  Future<void> _editCell(int r, int c) async {
    // Las filas de firmas que siguen a la planilla no forman parte del archivo.
    if (r >= _rows.length) return;
    final ref0 = '${String.fromCharCode(65 + c)}${r + 1}';
    final header = _isDataRow(r) ? ' · ${ExpenseReport.headers[c]}' : '';
    final v = await textInputDialog(
      context,
      title: 'Celda $ref0$header',
      label: 'Valor',
      initial: _rows[r][c],
      confirm: 'Aplicar',
    );
    if (v == null || v == _rows[r][c]) return;
    setState(() {
      _rows[r][c] = v;
      _edited.add((r, c));
      final totalRow = ExpenseReport.totalRowIndex(_rows);
      if (r == totalRow && c == 10) _totalEditedByHand = true;
      if (c == 10 && _isDataRow(r) && !_totalEditedByHand) {
        ExpenseReport.recomputeTotal(_rows, decimalSeparator: _report.settings.decimalSeparator);
        _edited.add((totalRow, 10));
      }
    });
    _rebuildPdf();
  }

  Future<void> _reset() async {
    final ok = await confirmDialog(
      context,
      title: 'Deshacer cambios',
      message: 'Se descartan las ${_edited.length} celdas editadas.',
      confirm: 'Deshacer',
    );
    if (!ok) return;
    setState(() {
      _rows = _copy(_original);
      _edited.clear();
      _totalEditedByHand = false;
    });
    _rebuildPdf();
  }

  Uint8List _bytes() =>
      _xlsx ? ReportXlsx.build(_rows, logoPng: _logo, totalByHand: _totalEditedByHand) : _report.csv(_rows);

  /// Bytes de la planilla. El Excel lleva el logo, que se carga junto con las fotos.
  Future<Uint8List> _fileBytes() async {
    if (_xlsx && _logo == null) await _loadLogo();
    return _bytes();
  }

  Future<void> _loadLogo() async {
    try {
      _logo = (await rootBundle.load('assets/images/altona_logo.png')).buffer.asUint8List();
    } catch (_) {}
  }

  Future<void> _save() async {
    final out = ref.read(fileOutputProvider);
    try {
      final ok = await out.saveAs(bytes: await _fileBytes(), fileName: _fileName, mimeType: _mime);
      if (!mounted || !ok) return;
      if (!widget.includePdf) {
        showSnack(context, 'Archivo guardado: $_fileName');
        return;
      }
      final (pdf, _) = await _readyPdf();
      if (!mounted) return;
      if (kIsWeb) {
        // Safari bloquea una segunda descarga que no venga de un toque nuevo.
        final go = await confirmDialog(
          context,
          title: _xlsx ? 'Excel descargado' : 'CSV descargado',
          message: 'Ahora descargá el PDF con las fotos de los comprobantes ($_pdfName).',
          confirm: 'Descargar PDF',
          cancel: 'Ahora no',
        );
        if (!go) return;
      }
      final ok2 = await out.saveAs(bytes: pdf, fileName: _pdfName, mimeType: 'application/pdf');
      if (mounted && ok2) showSnack(context, 'Archivos guardados: $_fileName y $_pdfName');
    } catch (e) {
      if (mounted) showSnack(context, 'No se pudo guardar: $e', error: true);
    }
  }

  Future<void> _share(Rect? origin) async {
    try {
      final files = [OutputFile(await _fileBytes(), _fileName, _mime)];
      if (widget.includePdf) {
        final (pdf, waited) = await _readyPdf();
        if (!mounted) return;
        if (waited && kIsWeb) {
          // Después de esperar, el navegador necesita un toque nuevo para abrir la hoja de compartir.
          final go = await confirmDialog(
            context,
            title: 'Archivos listos',
            message: '$_fileName y $_pdfName',
            confirm: 'Compartir',
          );
          if (!go) return;
        }
        files.add(OutputFile(pdf, _pdfName, 'application/pdf'));
      }
      await ref
          .read(fileOutputProvider)
          .shareAll(files, subject: _csvName.substring(0, _csvName.length - 4), origin: origin);
    } catch (e) {
      if (mounted) showSnack(context, 'No se pudo compartir: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Revisar planilla'),
            Text(_fileName, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ],
        ),
        actions: [
          if (_edited.isNotEmpty)
            IconButton(tooltip: 'Deshacer cambios', onPressed: _reset, icon: const Icon(Icons.undo)),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _issuesPanel(t),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Tocá una celda para corregirla; con dos dedos acercás o alejás la hoja. Los cambios valen sólo para este archivo; '
              'para corregir el comprobante en sí, editalo desde Historial.'
              '${widget.includePdf ? ' Junto con la planilla va $_pdfName, con la foto de cada ticket.' : ''}',
              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: ReportSheetView(
              rows: _rows,
              edited: _edited,
              issues: {
                for (final i in _issues)
                  if (i.row != null && !_isFixed(i)) (i.row!, i.col ?? 0),
              },
              onTapCell: _editCell,
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Builder(
                  builder: (bctx) {
                    return OutlinedButton.icon(
                      onPressed: () {
                        final box = bctx.findRenderObject() as RenderBox?;
                        _share(box == null ? null : box.localToGlobal(Offset.zero) & box.size);
                      },
                      icon: const Icon(Icons.ios_share),
                      label: const Text('Compartir'),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Guardar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _issuesPanel(ThemeData t) {
    if (_issues.isEmpty) {
      return Card(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        color: t.colorScheme.secondaryContainer,
        child: const ListTile(
          leading: Icon(Icons.check_circle_outline),
          title: Text('No se encontraron problemas'),
          subtitle: Text('Revisá igual fechas e importes antes de enviarla.'),
        ),
      );
    }
    final pending = _issues.where((i) => !_isFixed(i)).length;
    final warn = pending == 0
        ? t.colorScheme.secondaryContainer
        : t.brightness == Brightness.dark
        ? const Color(0xFF4A3A10)
        : const Color(0xFFFFF3CD);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      color: warn,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(pending == 0 ? Icons.check_circle_outline : Icons.warning_amber_rounded),
            title: Text(
              pending == 0
                  ? 'Todo corregido'
                  : '$pending ${pending == 1 ? 'cosa' : 'cosas'} para revisar'
                        '${pending < _issues.length ? ' (de ${_issues.length})' : ''}',
            ),
            trailing: Icon(_showIssues ? Icons.expand_less : Icons.expand_more),
            onTap: () => setState(() => _showIssues = !_showIssues),
          ),
          if (_showIssues)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 8),
                children: [
                  for (final i in _issues)
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      leading: SizedBox(
                        width: 52,
                        child: Text(i.ref, style: t.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                      ),
                      title: Text(
                        i.message,
                        style: _isFixed(i) ? const TextStyle(decoration: TextDecoration.lineThrough) : null,
                      ),
                      trailing: i.row == null ? null : Icon(_isFixed(i) ? Icons.check : Icons.edit_outlined, size: 18),
                      onTap: i.row == null ? null : () => _editCell(i.row!, i.col ?? 0),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
