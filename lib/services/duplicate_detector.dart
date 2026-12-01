import '../models/receipt.dart';
import 'ocr/text_normalizer.dart';

/// Motivo por el cual dos comprobantes parecen el mismo.
class DuplicateMatch {
  const DuplicateMatch(this.receipt, this.reason);
  final Receipt receipt;
  final String reason;
}

/// Reglas de detección de duplicados.
class DuplicateDetector {
  static String _norm(String s) => TextNormalizer.upper(s).replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static String _digits(String? s) => (s ?? '').replaceAll(RegExp(r'\D'), '');

  /// Similitud entre nombres de comercio (0..1) basada en bigramas.
  static double merchantSimilarity(String a, String b) {
    final x = _norm(a);
    final y = _norm(b);
    if (x.isEmpty || y.isEmpty) return 0;
    if (x == y || x.contains(y) || y.contains(x)) return 1;
    Set<String> grams(String s) => {for (var i = 0; i < s.length - 1; i++) s.substring(i, i + 2)};
    final gx = grams(x);
    final gy = grams(y);
    if (gx.isEmpty || gy.isEmpty) return 0;
    final inter = gx.intersection(gy).length;
    return 2 * inter / (gx.length + gy.length);
  }

  /// Devuelve el motivo si [candidate] parece duplicado de [existing], o `null`.
  static String? check(Receipt candidate, Receipt existing) {
    if (candidate.id == existing.id) return null;
    final cuitA = _digits(candidate.cuit);
    final numA = _digits(candidate.receiptNumber);
    if (numA.isNotEmpty && numA == _digits(existing.receiptNumber)) {
      if (cuitA.isNotEmpty && cuitA == _digits(existing.cuit)) {
        return 'Mismo CUIT y número de comprobante';
      }
      if (merchantSimilarity(candidate.merchant, existing.merchant) >= 0.6) {
        return 'Mismo comercio y número de comprobante';
      }
    }
    final sameDate = candidate.date != null && candidate.date == existing.date;
    final sameAmount =
        candidate.amountCents != null &&
        candidate.amountCents == existing.amountCents &&
        candidate.currency == existing.currency;
    if (sameDate && sameAmount) {
      final sim = merchantSimilarity(candidate.merchant, existing.merchant);
      final sameTime = candidate.time != null && candidate.time == existing.time;
      if (sim >= 0.6 || sameTime || candidate.merchant.isEmpty || existing.merchant.isEmpty) {
        return 'Misma fecha, importe y comercio';
      }
    }
    return null;
  }
}
