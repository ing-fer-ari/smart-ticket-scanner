import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/providers.dart';
import '../../navigation/app_router.dart';
import '../../widgets/brand_logo.dart';
import '../batch_scanner/batch_controller.dart';
import '../scanner/scan_flow.dart';

class _Action {
  const _Action(this.title, this.subtitle, this.icon, this.onTap, {this.primary = false});
  final String title;
  final String subtitle;
  final IconData icon;
  final void Function(BuildContext, WidgetRef) onTap;
  final bool primary;
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static final _actions = <_Action>[
    _Action(
      'ESCANEAR TICKET',
      'Fotografiar un comprobante',
      Icons.document_scanner_outlined,
      (c, r) => ScanFlow.scanWithCamera(c, r),
      primary: true,
    ),
    _Action(
      'ESCANEO MÚLTIPLE',
      'Varios comprobantes seguidos',
      Icons.burst_mode_outlined,
      (c, r) => ScanFlow.startBatch(c, r),
    ),
    _Action(
      'IMPORTAR IMAGEN',
      'Desde la galería',
      Icons.photo_library_outlined,
      (c, r) => ScanFlow.importFromGallery(c, r),
    ),
    _Action('HISTORIAL', 'Buscar y filtrar', Icons.receipt_long_outlined, (c, r) => AppRouter.history(c)),
    _Action('ESTADÍSTICAS', 'Gastos y evolución', Icons.insights_outlined, (c, r) => AppRouter.dashboard(c)),
    _Action('EXPORTAR', 'Excel o informe CSV', Icons.file_download_outlined, (c, r) => AppRouter.export(c)),
    _Action('CONFIGURACIÓN', 'Planillas, formatos y datos', Icons.settings_outlined, (c, r) => AppRouter.settings(c)),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final pending = ref.watch(batchProvider).where((d) => !d.isSaved).length;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: const Align(alignment: Alignment.centerLeft, child: BrandLogo(height: 34)),
        actions: [
          if (pending > 0)
            TextButton.icon(
              onPressed: () => AppRouter.batch(context),
              icon: Badge(label: Text('$pending'), child: const Icon(Icons.pending_actions_outlined)),
              label: const Text('Pendientes'),
            ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 600;
            final columns = c.maxWidth >= 900 ? 4 : (wide ? 3 : 2);
            return CustomScrollView(
              slivers: [
                const SliverToBoxAdapter(child: _MonthSummary()),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: wide ? 1.5 : 1.15,
                    ),
                    delegate: SliverChildBuilderDelegate((context, i) {
                      final a = _actions[i];
                      final bg = a.primary ? t.colorScheme.primary : t.colorScheme.surfaceContainerLow;
                      final fg = a.primary ? t.colorScheme.onPrimary : t.colorScheme.onSurface;
                      return Material(
                        color: bg,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => a.onTap(context, ref),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Icon(a.icon, size: 32, color: a.primary ? fg : t.colorScheme.primary),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      a.title,
                                      style: t.textTheme.titleSmall?.copyWith(color: fg, fontWeight: FontWeight.w700),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      a.subtitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.textTheme.bodySmall?.copyWith(color: fg.withValues(alpha: 0.75)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }, childCount: _actions.length),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                    child: Row(
                      children: [
                        Icon(Icons.lock_outline, size: 16, color: t.colorScheme.onSurfaceVariant),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Todo se procesa y guarda en este dispositivo. No se envían imágenes a ningún servidor.',
                            style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MonthSummary extends ConsumerWidget {
  const _MonthSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final fmt = ref.watch(formattersProvider);
    final currency = ref.watch(settingsProvider).defaultCurrency;
    final all = ref.watch(allReceiptsProvider);
    final now = DateTime.now();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: all.when(
            loading: () => const SizedBox(height: 64, child: Center(child: CircularProgressIndicator())),
            error: (e, _) => Text('No se pudieron leer los datos: $e'),
            data: (list) {
              final month = list.where((r) {
                final d = r.date ?? r.createdAt;
                return d.year == now.year && d.month == now.month && r.currency == currency;
              }).toList();
              final total = month.fold<int>(0, (s, r) => s + (r.amountCents ?? 0));
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Gastos de ${Formatters.monthLabel(now.year, now.month).toLowerCase()}',
                          style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            fmt.money(total, currency: currency),
                            style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('${month.length}', style: t.textTheme.headlineSmall),
                      Text(month.length == 1 ? 'comprobante' : 'comprobantes', style: t.textTheme.bodySmall),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
