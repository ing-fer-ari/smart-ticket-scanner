/// Un importe encontrado dentro de un renglón de texto.
class AmountToken {
  const AmountToken({
    required this.cents,
    required this.raw,
    required this.start,
    required this.end,
    required this.hasDecimals,
    required this.hasCurrencySymbol,
  });

  final int cents;
  final String raw;
  final int start;
  final int end;
  final bool hasDecimals;
  final bool hasCurrencySymbol;

  @override
  String toString() => 'AmountToken($raw → $cents)';
}

/// Interpreta importes en formatos argentinos e internacionales:
/// `$ 15.250,50`, `15,250.50`, `15250.50`, `15250,5`, `1.250`, `15250`.
class AmountParser {
  /// Convierte un texto con un número a centavos. Devuelve `null` si no es un número.
  static int? parseToCents(String input) {
    var s = input.replaceAll(RegExp(r'[^0-9.,\-]'), '');
    var negative = false;
    if (s.startsWith('-')) {
      negative = true;
    }
    s = s.replaceAll('-', '');
    if (s.isEmpty || !RegExp(r'\d').hasMatch(s)) return null;
    // Quitar separadores sobrantes en los extremos.
    s = s.replaceAll(RegExp(r'^[.,]+|[.,]+$'), '');
    if (s.isEmpty) return null;

    final lastDot = s.lastIndexOf('.');
    final lastComma = s.lastIndexOf(',');
    String integerPart;
    String decimalPart = '';

    if (lastDot >= 0 && lastComma >= 0) {
      // El último separador es el decimal.
      final dec = lastDot > lastComma ? '.' : ',';
      final idx = dec == '.' ? lastDot : lastComma;
      integerPart = s.substring(0, idx).replaceAll(RegExp(r'[.,]'), '');
      decimalPart = s.substring(idx + 1);
    } else if (lastDot >= 0 || lastComma >= 0) {
      final sep = lastDot >= 0 ? '.' : ',';
      final count = sep.allMatches(s).length;
      final idx = s.lastIndexOf(sep);
      final after = s.length - idx - 1;
      if (count > 1) {
        // 1.234.567 → separador de miles. 1.234.56 (raro) → el último es decimal.
        if (after == 3) {
          integerPart = s.replaceAll(sep, '');
        } else {
          integerPart = s.substring(0, idx).replaceAll(sep, '');
          decimalPart = s.substring(idx + 1);
        }
      } else {
        final intPart = s.substring(0, idx);
        if (after == 3 && intPart != '0' && intPart.isNotEmpty) {
          integerPart = intPart + s.substring(idx + 1); // separador de miles
        } else {
          integerPart = intPart;
          decimalPart = s.substring(idx + 1);
        }
      }
    } else {
      integerPart = s;
    }

    if (integerPart.isEmpty) integerPart = '0';
    if (!RegExp(r'^\d+$').hasMatch(integerPart)) return null;
    if (decimalPart.isNotEmpty && !RegExp(r'^\d+$').hasMatch(decimalPart)) return null;
    if (integerPart.length > 12) return null;

    // Redondeo a 2 decimales.
    var cents = int.parse(integerPart) * 100;
    if (decimalPart.isNotEmpty) {
      final padded = '${decimalPart}000'.substring(0, 3);
      final frac = int.parse(padded); // milésimos
      cents += (frac / 10).round();
    }
    return negative ? -cents : cents;
  }

  // Patrones que no son importes y deben quitarse del renglón antes de buscar números.
  static final _dateRe = RegExp(r'\b\d{1,2}\s*[/\-]\s*\d{1,2}\s*[/\-]\s*\d{2,4}\b|\b\d{4}-\d{2}-\d{2}\b');
  static final _timeRe = RegExp(r'\b\d{1,2}:\d{2}(:\d{2})?\b');
  static final _cuitRe = RegExp(r'\b\d{2}\s*-\s*\d{8}\s*-\s*\d\b|\b(20|23|24|27|30|33|34)\d{9}\b');
  static final _receiptNoRe = RegExp(r'\b\d{4,5}\s*-\s*\d{8}\b');
  static final _percentRe = RegExp(r'\d+(?:[.,]\d+)?\s*%');
  static final _longDigitsRe = RegExp(r'\d{13,}');
  static final _amountRe = RegExp(
    r'(?<![\d.,])-?\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{1,2})?(?![\d])|(?<![\d.,])-?\d+(?:[.,]\d{1,2})?(?![\d.,]*\d)',
  );

  /// Reemplaza por espacios las partes del texto que no son importes,
  /// conservando las posiciones.
  static String maskNonAmounts(String row) {
    var s = row;
    for (final re in [_dateRe, _timeRe, _cuitRe, _receiptNoRe, _percentRe, _longDigitsRe]) {
      s = s.replaceAllMapped(re, (m) => ' ' * m[0]!.length);
    }
    return s;
  }

  /// Busca todos los importes de un renglón.
  static List<AmountToken> findAmounts(String row) {
    final masked = maskNonAmounts(row);
    final result = <AmountToken>[];
    for (final m in _amountRe.allMatches(masked)) {
      final raw = m[0]!;
      final cents = parseToCents(raw);
      if (cents == null) continue;
      final before = masked.substring(0, m.start);
      final hasSymbol = RegExp(r'(\$|US\$|U\$S|USD|ARS|€)\s*$').hasMatch(before);
      final hasDecimals = RegExp(r'[.,]\d{1,2}$').hasMatch(raw) && !RegExp(r'^\d{1,3}[.,]\d{3}$').hasMatch(raw);
      result.add(
        AmountToken(
          cents: cents,
          raw: raw,
          start: m.start,
          end: m.end,
          hasDecimals: hasDecimals,
          hasCurrencySymbol: hasSymbol,
        ),
      );
    }
    return result;
  }
}
