import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/providers.dart';
import '../../models/app_settings.dart';
import '../../models/receipt_filter.dart';

Future<void> showHistoryFilterSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => const _FilterSheet(),
);

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet();

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late ReceiptFilter _f = ref.read(historyFilterProvider);
  late final _min = TextEditingController(text: ref.read(formattersProvider).moneyInput(_f.minCents));
  late final _max = TextEditingController(text: ref.read(formattersProvider).moneyInput(_f.maxCents));

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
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
      final m = ReceiptFilter.month(picked.year, picked.month);
      setState(() => _f = _f.copyWith(from: m.from, to: m.to));
    }
  }

  Future<void> _pickRange() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 366)),
      initialDateRange: _f.from != null && _f.to != null ? DateTimeRange(start: _f.from!, end: _f.to!) : null,
    );
    if (r != null) setState(() => _f = _f.copyWith(from: r.start, to: r.end));
  }

  void _apply() {
    final f = _f.copyWith(
      minCents: _min.text.trim().isEmpty ? null : Formatters.parseMoney(_min.text),
      maxCents: _max.text.trim().isEmpty ? null : Formatters.parseMoney(_max.text),
    );
    ref.read(historyFilterProvider.notifier).set(f);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final merchants = ref.watch(merchantsProvider).value ?? const <String>[];
    final fmt = ref.watch(formattersProvider);
    final t = Theme.of(context);

    Widget dropdown(String label, String? value, List<String> options, ValueChanged<String?> onChanged, IconData icon) {
      final all = [...options];
      if (value != null && !all.contains(value)) all.add(value);
      return DropdownButtonFormField<String?>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
        items: [
          const DropdownMenuItem<String?>(value: null, child: Text('Todos')),
          for (final o in all)
            DropdownMenuItem<String?>(
              value: o,
              child: Text(o, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: onChanged,
      );
    }

    final now = DateTime.now();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Filtros', style: t.textTheme.titleLarge),
            const SizedBox(height: 16),
            Text('Fecha', style: t.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: const Text('Este mes'),
                  onPressed: () {
                    final m = ReceiptFilter.month(now.year, now.month);
                    setState(() => _f = _f.copyWith(from: m.from, to: m.to));
                  },
                ),
                ActionChip(
                  label: const Text('Mes anterior'),
                  onPressed: () {
                    final p = DateTime(now.year, now.month - 1);
                    final m = ReceiptFilter.month(p.year, p.month);
                    setState(() => _f = _f.copyWith(from: m.from, to: m.to));
                  },
                ),
                ActionChip(
                  avatar: const Icon(Icons.calendar_month, size: 18),
                  label: const Text('Elegir mes'),
                  onPressed: _pickMonth,
                ),
                ActionChip(
                  avatar: const Icon(Icons.date_range, size: 18),
                  label: const Text('Rango'),
                  onPressed: _pickRange,
                ),
                if (_f.from != null || _f.to != null)
                  InputChip(
                    label: Text('${fmt.date(_f.from)} – ${fmt.date(_f.to)}'),
                    onDeleted: () => setState(() => _f = _f.copyWith(from: null, to: null)),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            dropdown(
              'Comercio',
              _f.merchant,
              merchants,
              (v) => setState(() => _f = _f.copyWith(merchant: v)),
              Icons.storefront_outlined,
            ),
            const SizedBox(height: 12),
            dropdown(
              'Categoría',
              _f.category,
              settings.categories,
              (v) => setState(() => _f = _f.copyWith(category: v)),
              Icons.label_outline,
            ),
            const SizedBox(height: 12),
            dropdown(
              'Método de pago',
              _f.paymentMethod,
              settings.paymentMethods,
              (v) => setState(() => _f = _f.copyWith(paymentMethod: v)),
              Icons.payments_outlined,
            ),
            const SizedBox(height: 12),
            dropdown(
              'Moneda',
              _f.currency,
              kCurrencies,
              (v) => setState(() => _f = _f.copyWith(currency: v)),
              Icons.currency_exchange,
            ),
            const SizedBox(height: 16),
            Text('Importe', style: t.textTheme.labelLarge),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _min,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    decoration: const InputDecoration(labelText: 'Mínimo'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _max,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    decoration: const InputDecoration(labelText: 'Máximo'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      ref.read(historyFilterProvider.notifier).set(ReceiptFilter(query: _f.query));
                      Navigator.pop(context);
                    },
                    child: const Text('Limpiar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(onPressed: _apply, child: const Text('Aplicar')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
