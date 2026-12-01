import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class BarDatum {
  const BarDatum(this.label, this.value, {this.caption});
  final String label;
  final double value;
  final String? caption;
}

/// Barras horizontales (categorías, comercios). Accesible y adaptable a tema claro/oscuro.
class HorizontalBarChart extends StatelessWidget {
  const HorizontalBarChart({super.key, required this.data, required this.format, this.maxItems = 8});

  final List<BarDatum> data;
  final String Function(double) format;
  final int maxItems;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final items = data.take(maxItems).toList();
    final max = items.fold<double>(0, (m, d) => math.max(m, d.value));
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text('Sin datos', style: TextStyle(color: t.colorScheme.onSurfaceVariant)),
      );
    }
    return Column(
      children: [
        for (final d in items)
          Semantics(
            label: '${d.label}: ${format(d.value)}',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          d.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.bodyMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(format(d.value), style: t.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: max == 0 ? 0 : d.value / max,
                      minHeight: 8,
                      backgroundColor: t.colorScheme.surfaceContainerHighest,
                    ),
                  ),
                  if (d.caption != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        d.caption!,
                        style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Columnas verticales para la evolución mensual.
class VerticalBarChart extends StatelessWidget {
  const VerticalBarChart({super.key, required this.data, required this.format, this.height = 180});

  final List<BarDatum> data;
  final String Function(double) format;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final max = data.fold<double>(0, (m, d) => math.max(m, d.value));
    if (data.isEmpty) {
      return SizedBox(
        height: height,
        child: const Center(child: Text('Sin datos')),
      );
    }
    return SizedBox(
      height: height + 36,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < data.length; i++)
            Expanded(
              child: Tooltip(
                message: '${data[i].label}: ${format(data[i].value)}',
                child: Semantics(
                  label: '${data[i].label}: ${format(data[i].value)}',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          height: max == 0 ? 2 : math.max(2, height * data[i].value / max),
                          decoration: BoxDecoration(
                            color: i == data.length - 1
                                ? t.colorScheme.primary
                                : t.colorScheme.primary.withValues(alpha: 0.55),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          data[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: t.textTheme.labelSmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
