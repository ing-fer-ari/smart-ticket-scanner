import '../../models/receipt.dart';

enum StatsPeriod {
  last12('Últimos 12 meses'),
  thisYear('Este año'),
  thisMonth('Este mes'),
  all('Todo');

  const StatsPeriod(this.label);
  final String label;
}

class MonthTotal {
  const MonthTotal(this.year, this.month, this.cents, this.count);
  final int year;
  final int month;
  final int cents;
  final int count;
}

class DashboardStats {
  const DashboardStats({
    required this.totalCents,
    required this.count,
    required this.averageCents,
    required this.currentMonthCents,
    required this.monthly,
    required this.byCategory,
    required this.byMerchant,
    required this.currencies,
  });

  final int totalCents;
  final int count;
  final int averageCents;
  final int currentMonthCents;
  final List<MonthTotal> monthly;

  /// Ordenados de mayor a menor.
  final List<MapEntry<String, int>> byCategory;
  final List<MapEntry<String, int>> byMerchant;
  final Set<String> currencies;

  /// Calcula las estadísticas de [currency] dentro de [period].
  static DashboardStats compute(
    List<Receipt> all, {
    required String currency,
    required StatsPeriod period,
    DateTime? now,
  }) {
    final n = now ?? DateTime.now();
    final currencies = all.map((r) => r.currency).toSet();
    DateTime? from;
    switch (period) {
      case StatsPeriod.last12:
        from = DateTime(n.year, n.month - 11, 1);
      case StatsPeriod.thisYear:
        from = DateTime(n.year, 1, 1);
      case StatsPeriod.thisMonth:
        from = DateTime(n.year, n.month, 1);
      case StatsPeriod.all:
        from = null;
    }
    final list = all.where((r) {
      if (r.currency != currency || r.amountCents == null) return false;
      final d = r.date ?? r.createdAt;
      return from == null || !d.isBefore(from);
    }).toList();

    var total = 0, current = 0;
    final byMonth = <int, (int, int)>{};
    final byCat = <String, int>{};
    final byMer = <String, int>{};
    for (final r in list) {
      final c = r.amountCents!;
      total += c;
      final d = r.date ?? r.createdAt;
      if (d.year == n.year && d.month == n.month) current += c;
      final key = d.year * 12 + d.month - 1;
      final prev = byMonth[key] ?? (0, 0);
      byMonth[key] = (prev.$1 + c, prev.$2 + 1);
      final cat = r.category ?? 'Sin categoría';
      byCat[cat] = (byCat[cat] ?? 0) + c;
      final mer = r.merchant.trim().isEmpty ? 'Sin comercio' : r.merchant.trim();
      byMer[mer] = (byMer[mer] ?? 0) + c;
    }

    // Serie mensual continua (incluye meses sin gastos).
    final monthly = <MonthTotal>[];
    if (byMonth.isNotEmpty || from != null) {
      final endKey = n.year * 12 + n.month - 1;
      var startKey = from != null ? from.year * 12 + from.month - 1 : byMonth.keys.reduce((a, b) => a < b ? a : b);
      if (endKey - startKey > 35) startKey = endKey - 35;
      for (var k = startKey; k <= endKey; k++) {
        final v = byMonth[k] ?? (0, 0);
        monthly.add(MonthTotal(k ~/ 12, k % 12 + 1, v.$1, v.$2));
      }
    }

    List<MapEntry<String, int>> sorted(Map<String, int> m) =>
        m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return DashboardStats(
      totalCents: total,
      count: list.length,
      averageCents: list.isEmpty ? 0 : (total / list.length).round(),
      currentMonthCents: current,
      monthly: monthly,
      byCategory: sorted(byCat),
      byMerchant: sorted(byMer),
      currencies: currencies,
    );
  }
}
