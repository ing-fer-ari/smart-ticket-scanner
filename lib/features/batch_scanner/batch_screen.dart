import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../models/draft_receipt.dart';
import '../../navigation/app_router.dart';
import '../../widgets/common.dart';
import '../scanner/review_screen.dart';
import '../scanner/scan_flow.dart';
import 'batch_controller.dart';

/// Revisión de los registros provisionales del escaneo múltiple.
class BatchScreen extends ConsumerStatefulWidget {
  const BatchScreen({super.key});

  @override
  ConsumerState<BatchScreen> createState() => _BatchScreenState();
}

class _BatchScreenState extends ConsumerState<BatchScreen> {
  final Set<String> _selected = {};

  Future<void> _open(DraftReceipt d) async {
    if (d.status != DraftStatus.ready) return;
    final result = await Navigator.push<ReviewResult>(
      context,
      MaterialPageRoute(
        builder: (_) => ReviewScreen.draft(draft: d, mode: ReviewMode.batchDraft),
      ),
    );
    if (result == null || !mounted) return;
    ref.read(batchProvider.notifier).update(result.draft);
    if (result.saved != null) showSnack(context, 'Comprobante guardado.');
  }

  Future<void> _saveSelected(List<DraftReceipt> drafts) async {
    final ids = _selected.isEmpty ? drafts.map((d) => d.id) : _selected;
    final r = await runWithProgress(context, 'Guardando…', () => ref.read(batchProvider.notifier).saveEligible(ids));
    if (!mounted) return;
    final parts = <String>['${r.saved} guardado${r.saved == 1 ? '' : 's'}'];
    if (r.needsReview > 0) parts.add('${r.needsReview} con datos dudosos para revisar');
    if (r.duplicates > 0) {
      parts.add('${r.duplicates} posible${r.duplicates == 1 ? '' : 's'} duplicado${r.duplicates == 1 ? '' : 's'}');
    }
    showSnack(context, parts.join(' · '));
  }

  Future<void> _discardSelected() async {
    final ok = await confirmDialog(
      context,
      title: 'Descartar',
      message:
          'Se descartarán ${_selected.length} registro(s) provisional(es) no guardados. Los ya guardados no se borran.',
      confirm: 'Descartar',
      destructive: true,
    );
    if (!ok) return;
    await ref.read(batchProvider.notifier).remove(_selected.toList());
    setState(_selected.clear);
  }

  void _exportSelected(List<DraftReceipt> drafts) {
    final source = _selected.isEmpty ? drafts : drafts.where((d) => _selected.contains(d.id));
    final ids = source.where((d) => d.isSaved).map((d) => d.id).toList();
    if (ids.isEmpty) {
      showSnack(context, 'Primero guardá los comprobantes que querés exportar.');
      return;
    }
    AppRouter.export(context, receiptIds: ids);
  }

  @override
  Widget build(BuildContext context) {
    final drafts = ref.watch(batchProvider);
    final threshold = ref.watch(settingsProvider).confidenceThreshold;
    final fmt = ref.watch(formattersProvider);
    final t = Theme.of(context);
    _selected.removeWhere((id) => !drafts.any((d) => d.id == id));
    final busy = drafts.where((d) => d.isBusy).length;
    final pending = drafts.where((d) => !d.isSaved).length;
    final allSelected = drafts.isNotEmpty && _selected.length == drafts.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(_selected.isEmpty ? 'Escaneo múltiple' : '${_selected.length} seleccionados'),
        actions: [
          if (drafts.isNotEmpty)
            IconButton(
              tooltip: allSelected ? 'Quitar selección' : 'Seleccionar todo',
              icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
              onPressed: () => setState(() {
                if (allSelected) {
                  _selected.clear();
                } else {
                  _selected.addAll(drafts.map((d) => d.id));
                }
              }),
            ),
          if (_selected.isNotEmpty)
            IconButton(tooltip: 'Descartar', icon: const Icon(Icons.delete_outline), onPressed: _discardSelected),
          if (drafts.any((d) => d.isSaved))
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'clear') ref.read(batchProvider.notifier).clearSaved();
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 'clear', child: Text('Quitar los ya guardados'))],
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => ScanFlow.startBatch(context, ref, openBatchScreen: false),
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Agregar fotos'),
      ),
      body: drafts.isEmpty
          ? EmptyState(
              icon: Icons.burst_mode_outlined,
              title: 'No hay comprobantes en el lote',
              message: 'Tocá "Agregar fotos" para fotografiar varios comprobantes seguidos.',
            )
          : Column(
              children: [
                if (busy > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Row(
                      children: [
                        const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        const SizedBox(width: 10),
                        Text('Procesando $busy foto${busy == 1 ? '' : 's'}…'),
                      ],
                    ),
                  ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                    itemCount: drafts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final d = drafts[i];
                      final r = d.receipt;
                      final doubts = d.status == DraftStatus.ready ? d.doubtfulFields(threshold) : const [];
                      final (label, color, icon) = switch (d.status) {
                        DraftStatus.preparing ||
                        DraftStatus.processing => ('Procesando', t.colorScheme.onSurfaceVariant, Icons.hourglass_top),
                        DraftStatus.error => ('Error', t.colorScheme.error, Icons.error_outline),
                        DraftStatus.saved => (
                          'Guardado',
                          AppTheme.confidenceColor(context, 1, threshold),
                          Icons.check_circle,
                        ),
                        DraftStatus.ready when d.hasDoubts(threshold) => (
                          'Revisar (${doubts.length})',
                          AppTheme.doubtBorder(context),
                          Icons.warning_amber_rounded,
                        ),
                        DraftStatus.ready => ('Listo', AppTheme.confidenceColor(context, 1, threshold), Icons.task_alt),
                      };
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: d.status == DraftStatus.ready ? () => _open(d) : null,
                          onLongPress: () =>
                              setState(() => _selected.contains(d.id) ? _selected.remove(d.id) : _selected.add(d.id)),
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: _selected.contains(d.id),
                                  onChanged: (v) =>
                                      setState(() => v == true ? _selected.add(d.id) : _selected.remove(d.id)),
                                ),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: SizedBox(
                                    width: 56,
                                    height: 72,
                                    child: d.isSaved
                                        ? LocalImage(
                                            path: ref
                                                .read(imageStorageProvider)
                                                .imagePath(r?.processedImageFile ?? r?.imageFile),
                                            fit: BoxFit.cover,
                                            cacheWidth: 160,
                                          )
                                        : LocalImage(
                                            path: d.processedPath ?? d.workingPath ?? d.originalPath,
                                            fit: BoxFit.cover,
                                            cacheWidth: 160,
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        r == null || r.merchant.isEmpty ? 'Comercio sin detectar' : r.merchant,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: t.textTheme.titleSmall,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        r == null
                                            ? (d.error ?? '')
                                            : '${r.date == null ? 'Sin fecha' : fmt.date(r.date)} · ${fmt.money(r.amountCents, currency: r.currency)}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: t.textTheme.bodySmall,
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Icon(icon, size: 16, color: color),
                                          const SizedBox(width: 4),
                                          Text(label, style: t.textTheme.labelMedium?.copyWith(color: color)),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                if (d.status == DraftStatus.error)
                                  IconButton(
                                    tooltip: 'Reintentar',
                                    icon: const Icon(Icons.refresh),
                                    onPressed: () => ref.read(batchProvider.notifier).retry(d.id),
                                  )
                                else if (d.status == DraftStatus.ready)
                                  const Icon(Icons.chevron_right),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
      bottomNavigationBar: drafts.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _exportSelected(drafts),
                        icon: const Icon(Icons.file_download_outlined),
                        label: Text(_selected.isEmpty ? 'Exportar' : 'Exportar sel.'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: pending == 0 ? null : () => _saveSelected(drafts),
                        icon: const Icon(Icons.save_outlined),
                        label: Text(_selected.isEmpty ? 'Guardar todos' : 'Guardar sel.'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
