import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/providers.dart';
import '../../widgets/bar_charts.dart';
import '../../widgets/common.dart';
import 'dashboard_stats.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  StatsPeriod _period = StatsPeriod.last12;
  String? _currency;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(allReceiptsProvider);
    final fmt = ref.watch(formattersProvider);
    final settings = ref.watch(settingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Estadísticas')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (all) {
          if (all.isEmpty) {
            return const EmptyState(
              icon: Icons.insights_outlined,
              title: 'Sin datos todavía',
              message: 'Las estadísticas aparecen cuando guardes comprobantes.',
            );
          }
          final currencies = all.map((r) => r.currency).toSet().toList()..sort();
          final currency =
              _currency ??
              (currencies.contains(settings.defaultCurrency) ? settings.defaultCurrency : currencies.first);
          final s = DashboardStats.compute(all, currency: currency, period: _period);
          String money(num cents) => fmt.money(cents.round(), currency: currency);
          String short(double cents) {
            final v = cents / 100;
            if (v >= 1e6) return '${fmt.number(v / 1e6, decimals: 1)} M';
            if (v >= 1e3) return '${fmt.number(v / 1e3, decimals: 0)} k';
            return fmt.number(v, decimals: 0);
          }

          return LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 840;
              final kpis = [
                _Kpi('Total del período', money(s.totalCents), Icons.account_balance_wallet_outlined),
                _Kpi('Comprobantes', '${s.count}', Icons.receipt_long_outlined),
                _Kpi('Gasto promedio', money(s.averageCents), Icons.functions),
                _Kpi('Este mes', money(s.currentMonthCents), Icons.calendar_today_outlined),
              ];
              final monthly = _Panel(
                title: 'Evolución mensual',
                child: VerticalBarChart(
                  data: [
                    for (final m
                        in s.monthly.length > 12 && !wide ? s.monthly.sublist(s.monthly.length - 12) : s.monthly)
                      BarDatum(Formatters.shortMonthLabel(m.year, m.month), m.cents.toDouble()),
                  ],
                  format: short,
                ),
              );
              final cats = _Panel(
                title: 'Gastos por categoría',
                child: HorizontalBarChart(
                  data: [
                    for (final e in s.byCategory)
                      BarDatum(
                        e.key,
                        e.value.toDouble(),
                        caption: s.totalCents == 0 ? null : '${(e.value * 100 / s.totalCents).toStringAsFixed(1)} %',
                      ),
                  ],
                  format: (v) => money(v),
                ),
              );
              final merchants = _Panel(
                title: 'Comercios con más gasto',
                child: HorizontalBarChart(
                  data: [for (final e in s.byMerchant) BarDatum(e.key, e.value.toDouble())],
                  format: (v) => money(v),
                ),
              );
              final monthTable = _Panel(
                title: 'Gastos mensuales',
                child: Column(
                  children: [
                    for (final m in s.monthly.reversed.where((m) => m.count > 0))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(Formatters.monthLabel(m.year, m.month)),
                        subtitle: Text('${m.count} comprobante${m.count == 1 ? '' : 's'}'),
                        trailing: Text(money(m.cents), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                  ],
                ),
              );

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in StatsPeriod.values)
                        ChoiceChip(
                          label: Text(p.label),
                          selected: p == _period,
                          onSelected: (_) => setState(() => _period = p),
                        ),
                    ],
                  ),
                  if (currencies.length > 1) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final cur in currencies)
                          FilterChip(
                            label: Text(cur),
                            selected: cur == currency,
                            onSelected: (_) => setState(() => _currency = cur),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: wide ? 4 : 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: wide ? 2.2 : 1.6,
                    children: kpis,
                  ),
                  const SizedBox(height: 16),
                  monthly,
                  const SizedBox(height: 16),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: cats),
                        const SizedBox(width: 16),
                        Expanded(child: merchants),
                      ],
                    )
                  else ...[
                    cats,
                    const SizedBox(height: 16),
                    merchants,
                  ],
                  const SizedBox(height: 16),
                  monthTable,
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, this.icon);
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: t.colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
