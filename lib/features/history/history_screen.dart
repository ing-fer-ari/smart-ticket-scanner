import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/providers.dart';
import '../../models/receipt.dart';
import '../../navigation/app_router.dart';
import '../../widgets/common.dart';
import '../scanner/review_screen.dart';
import 'history_filter_sheet.dart';

/// Historial con búsqueda, filtros y selección múltiple.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _search = TextEditingController();
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(historyFilterProvider).query;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(String id) => setState(() => _selected.contains(id) ? _selected.remove(id) : _selected.add(id));

  Future<void> _deleteSelected(List<Receipt> all) async {
    final list = all.where((r) => _selected.contains(r.id)).toList();
    final ok = await confirmDialog(
      context,
      title: 'Eliminar comprobantes',
      message: 'Se eliminarán ${list.length} comprobante(s) con sus fotos. Esta acción no se puede deshacer.',
      confirm: 'Eliminar',
      destructive: true,
    );
    if (!ok) return;
    await ref.read(receiptServiceProvider).deleteMany(list);
    ref.read(dataRevisionProvider.notifier).bump();
    setState(_selected.clear);
    if (mounted) showSnack(context, 'Comprobantes eliminados.');
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(historyFilterProvider);
    final data = ref.watch(historyProvider);
    final fmt = ref.watch(formattersProvider);
    final selecting = _selected.isNotEmpty;
    final list = data.value ?? const <Receipt>[];

    return Scaffold(
      appBar: AppBar(
        leading: selecting
            ? IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_selected.clear))
            : null,
        title: Text(selecting ? '${_selected.length} seleccionados' : 'Historial'),
        actions: selecting
            ? [
                IconButton(
                  tooltip: 'Seleccionar todo',
                  icon: const Icon(Icons.select_all),
                  onPressed: () => setState(() => _selected.addAll(list.map((r) => r.id))),
                ),
                IconButton(
                  tooltip: 'Exportar seleccionados',
                  icon: const Icon(Icons.file_download_outlined),
                  onPressed: () => AppRouter.export(context, receiptIds: _selected.toList()),
                ),
                IconButton(
                  tooltip: 'Eliminar',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _deleteSelected(list),
                ),
              ]
            : [
                IconButton(
                  tooltip: 'Exportar resultados',
                  icon: const Icon(Icons.file_download_outlined),
                  onPressed: list.isEmpty
                      ? null
                      : () => AppRouter.export(context, receiptIds: list.map((r) => r.id).toList()),
                ),
              ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: SearchBar(
                    controller: _search,
                    hintText: 'Buscar comercio, CUIT, número, nota…',
                    leading: const Icon(Icons.search),
                    elevation: const WidgetStatePropertyAll(0),
                    trailing: [
                      if (_search.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _search.clear();
                            ref.read(historyFilterProvider.notifier).set(filter.copyWith(query: ''));
                          },
                        ),
                    ],
                    onChanged: (v) => ref.read(historyFilterProvider.notifier).set(filter.copyWith(query: v)),
                  ),
                ),
                const SizedBox(width: 8),
                Badge(
                  isLabelVisible: filter.activeCount > 0,
                  label: Text('${filter.activeCount}'),
                  child: IconButton.filledTonal(
                    tooltip: 'Filtros',
                    icon: const Icon(Icons.tune),
                    onPressed: () => showHistoryFilterSheet(context),
                  ),
                ),
              ],
            ),
          ),
          if (filter.activeCount > 0) _ActiveFilters(),
          Expanded(
            child: data.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (items) {
                if (items.isEmpty) {
                  return EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: filter.isEmpty ? 'Todavía no hay comprobantes' : 'Sin resultados',
                    message: filter.isEmpty
                        ? 'Escaneá tu primer ticket desde la pantalla principal.'
                        : 'Probá con otros filtros o buscá otro texto.',
                    action: filter.isEmpty
                        ? null
                        : TextButton(
                            onPressed: () {
                              _search.clear();
                              ref.read(historyFilterProvider.notifier).clear();
                            },
                            child: const Text('Quitar filtros'),
                          ),
                  );
                }
                // Agrupado por mes, con total por moneda.
                final groups = <String, List<Receipt>>{};
                for (final r in items) {
                  final d = r.date ?? r.createdAt;
                  groups.putIfAbsent('${d.year}-${d.month}', () => []).add(r);
                }
                final entries = groups.entries.toList();
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: entries.length,
                  itemBuilder: (context, gi) {
                    final g = entries[gi];
                    final ym = g.key.split('-').map(int.parse).toList();
                    final totals = <String, int>{};
                    for (final r in g.value) {
                      totals[r.currency] = (totals[r.currency] ?? 0) + (r.amountCents ?? 0);
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SectionTitle(
                          Formatters.monthLabel(ym[0], ym[1]),
                          trailing: Text(
                            totals.entries.map((e) => fmt.money(e.value, currency: e.key)).join(' · '),
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                        ),
                        for (final r in g.value) _tile(r, fmt),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(Receipt r, Formatters fmt) {
    final t = Theme.of(context);
    final selected = _selected.contains(r.id);
    final thumb = ref.read(imageStorageProvider).imagePath(r.processedImageFile ?? r.imageFile);
    return ListTile(
      selected: selected,
      selectedTileColor: t.colorScheme.secondaryContainer.withValues(alpha: 0.5),
      leading: _selected.isNotEmpty
          ? Checkbox(value: selected, onChanged: (_) => _toggle(r.id))
          : ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 44,
                height: 56,
                child: LocalImage(path: thumb, fit: BoxFit.cover, cacheWidth: 120),
              ),
            ),
      title: Text(r.merchant.isEmpty ? 'Sin comercio' : r.merchant, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          fmt.date(r.date),
          if (r.time != null) fmt.time(r.time),
          if (r.category != null) r.category!,
          if (r.paymentMethod != null) r.paymentMethod!,
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        fmt.money(r.amountCents, currency: r.currency),
        style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      onLongPress: () => _toggle(r.id),
      onTap: _selected.isNotEmpty
          ? () => _toggle(r.id)
          : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReviewScreen.existing(receipt: r))),
    );
  }
}

class _ActiveFilters extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = ref.watch(historyFilterProvider);
    final fmt = ref.watch(formattersProvider);
    final n = ref.read(historyFilterProvider.notifier);
    final chips = <Widget>[
      if (f.from != null || f.to != null)
        InputChip(
          label: Text('${f.from == null ? '…' : fmt.date(f.from)} – ${f.to == null ? '…' : fmt.date(f.to)}'),
          onDeleted: () => n.set(f.copyWith(from: null, to: null)),
        ),
      if (f.merchant != null) InputChip(label: Text(f.merchant!), onDeleted: () => n.set(f.copyWith(merchant: null))),
      if (f.category != null) InputChip(label: Text(f.category!), onDeleted: () => n.set(f.copyWith(category: null))),
      if (f.paymentMethod != null)
        InputChip(label: Text(f.paymentMethod!), onDeleted: () => n.set(f.copyWith(paymentMethod: null))),
      if (f.minCents != null || f.maxCents != null)
        InputChip(
          label: Text(
            '${f.minCents == null ? '' : fmt.money(f.minCents)} – ${f.maxCents == null ? '' : fmt.money(f.maxCents)}',
          ),
          onDeleted: () => n.set(f.copyWith(minCents: null, maxCents: null)),
        ),
      if (f.currency != null) InputChip(label: Text(f.currency!), onDeleted: () => n.set(f.copyWith(currency: null))),
    ];
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [for (final c in chips) Padding(padding: const EdgeInsets.only(right: 8), child: c)],
      ),
    );
  }
}
