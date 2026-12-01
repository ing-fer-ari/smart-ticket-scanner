/// Filtros del historial. Todos opcionales.
class ReceiptFilter {
  const ReceiptFilter({
    this.query = '',
    this.from,
    this.to,
    this.merchant,
    this.category,
    this.paymentMethod,
    this.minCents,
    this.maxCents,
    this.currency,
  });

  final String query;
  final DateTime? from;
  final DateTime? to;
  final String? merchant;
  final String? category;
  final String? paymentMethod;
  final int? minCents;
  final int? maxCents;
  final String? currency;

  bool get isEmpty =>
      query.isEmpty &&
      from == null &&
      to == null &&
      merchant == null &&
      category == null &&
      paymentMethod == null &&
      minCents == null &&
      maxCents == null &&
      currency == null;

  int get activeCount =>
      [from ?? to, merchant, category, paymentMethod, minCents ?? maxCents, currency].where((e) => e != null).length;

  static const _unset = Object();

  ReceiptFilter copyWith({
    String? query,
    Object? from = _unset,
    Object? to = _unset,
    Object? merchant = _unset,
    Object? category = _unset,
    Object? paymentMethod = _unset,
    Object? minCents = _unset,
    Object? maxCents = _unset,
    Object? currency = _unset,
  }) => ReceiptFilter(
    query: query ?? this.query,
    from: identical(from, _unset) ? this.from : from as DateTime?,
    to: identical(to, _unset) ? this.to : to as DateTime?,
    merchant: identical(merchant, _unset) ? this.merchant : merchant as String?,
    category: identical(category, _unset) ? this.category : category as String?,
    paymentMethod: identical(paymentMethod, _unset) ? this.paymentMethod : paymentMethod as String?,
    minCents: identical(minCents, _unset) ? this.minCents : minCents as int?,
    maxCents: identical(maxCents, _unset) ? this.maxCents : maxCents as int?,
    currency: identical(currency, _unset) ? this.currency : currency as String?,
  );

  /// Filtro para un mes completo.
  static ReceiptFilter month(int year, int month) =>
      ReceiptFilter(from: DateTime(year, month, 1), to: DateTime(year, month + 1, 0));
}
