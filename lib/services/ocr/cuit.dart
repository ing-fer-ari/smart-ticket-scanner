/// Validación y formateo de CUIT/CUIL argentinos.
class Cuit {
  static const _weights = [5, 4, 3, 2, 7, 6, 5, 4, 3, 2];
  static const validPrefixes = {'20', '23', '24', '25', '26', '27', '30', '33', '34'};

  static String digitsOnly(String s) => s.replaceAll(RegExp(r'\D'), '');

  /// Verifica el dígito verificador (módulo 11).
  static bool isValid(String input) {
    final d = digitsOnly(input);
    if (d.length != 11) return false;
    if (!validPrefixes.contains(d.substring(0, 2))) return false;
    var sum = 0;
    for (var i = 0; i < 10; i++) {
      sum += int.parse(d[i]) * _weights[i];
    }
    final mod = 11 - (sum % 11);
    final check = mod == 11 ? 0 : (mod == 10 ? 9 : mod);
    return check == int.parse(d[10]);
  }

  /// Formato `XX-XXXXXXXX-X`.
  static String format(String input) {
    final d = digitsOnly(input);
    if (d.length != 11) return input.trim();
    return '${d.substring(0, 2)}-${d.substring(2, 10)}-${d.substring(10)}';
  }
}
