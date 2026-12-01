/// Normalización de texto OCR para comparar con palabras clave:
/// mayúsculas, sin acentos y con confusiones típicas del OCR corregidas
/// en contexto numérico.
class TextNormalizer {
  static const _accents = {
    'Á': 'A',
    'É': 'E',
    'Í': 'I',
    'Ó': 'O',
    'Ú': 'U',
    'Ü': 'U',
    'Ñ': 'N',
    'á': 'A',
    'é': 'E',
    'í': 'I',
    'ó': 'O',
    'ú': 'U',
    'ü': 'U',
    'ñ': 'N',
  };

  /// Mayúsculas sin acentos (la Ñ pasa a N para simplificar las reglas).
  static String upper(String s) {
    final b = StringBuffer();
    for (final ch in s.split('')) {
      b.write(_accents[ch] ?? ch.toUpperCase());
    }
    return b.toString();
  }

  /// Corrige confusiones letra/dígito (O→0, l/I→1, S→5, B→8) sólo dentro de
  /// secuencias que ya son mayormente numéricas (p. ej. "1O.25O,5O").
  static String fixDigits(String s) {
    return s.replaceAllMapped(RegExp(r'[0-9OoIlSB][0-9OoIlSB.,]*[0-9OoIlSB]'), (m) {
      final t = m[0]!;
      final digits = t.replaceAll(RegExp(r'[^0-9]'), '').length;
      final letters = t.replaceAll(RegExp(r'[^OoIlSB]'), '').length;
      if (digits == 0 || letters == 0) return t;
      final hasSeparator = t.contains('.') || t.contains(',');
      if (!hasSeparator && letters > digits / 2) return t;
      return t
          .replaceAll(RegExp('[Oo]'), '0')
          .replaceAll(RegExp('[Il]'), '1')
          .replaceAll('S', '5')
          .replaceAll('B', '8');
    });
  }
}
