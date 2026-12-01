import 'package:intl/intl.dart';

import '../models/app_settings.dart';
import '../services/ocr/amount_parser.dart';

/// Formateo de importes, fechas y horas según la configuración regional elegida.
class Formatters {
  Formatters(this.settings);

  final AppSettings settings;

  static const currencySymbols = {'ARS': r'$', 'USD': r'US$', 'EUR': '€', 'BRL': r'R$', 'UYU': r'$U', 'CLP': r'CLP$'};

  static String symbolFor(String currency) => currencySymbols[currency] ?? currency;

  /// Número con separadores configurables.
  static String formatNumber(
    num value, {
    int decimals = 2,
    String decimalSeparator = ',',
    String thousandsSeparator = '.',
  }) {
    final negative = value < 0;
    final fixed = value.abs().toStringAsFixed(decimals);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final b = StringBuffer();
    for (var i = 0; i < intPart.length; i++) {
      if (i > 0 && (intPart.length - i) % 3 == 0) b.write(thousandsSeparator);
      b.write(intPart[i]);
    }
    var out = b.toString();
    if (decimals > 0) out = '$out$decimalSeparator${parts[1]}';
    return negative ? '-$out' : out;
  }

  String number(num value, {int decimals = 2, bool thousands = true}) => formatNumber(
    value,
    decimals: decimals,
    decimalSeparator: settings.decimalSeparator,
    thousandsSeparator: thousands ? settings.thousandsSeparator : '',
  );

  /// Importe para mostrar en pantalla: `$ 15.250,50`.
  String money(int? cents, {String currency = 'ARS', bool withSymbol = true}) {
    if (cents == null) return '—';
    final n = number(cents / 100);
    return withSymbol ? '${symbolFor(currency)} $n' : n;
  }

  /// Importe para un campo de texto editable (sin símbolo).
  String moneyInput(int? cents) => cents == null ? '' : number(cents / 100);

  String date(DateTime? d) => d == null ? '' : DateFormat(settings.dateFormat, 'es_AR').format(d);

  /// [hms] en formato `HH:mm:ss`.
  String time(String? hms) {
    final t = parseTime(hms);
    if (t == null) return hms ?? '';
    return DateFormat(settings.timeFormat, 'es_AR').format(t);
  }

  static DateTime? parseTime(String? hms) {
    if (hms == null || hms.isEmpty) return null;
    final m = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?$').firstMatch(hms.trim());
    if (m == null) return null;
    return DateTime(2000, 1, 1, int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3] ?? '0'));
  }

  /// Normaliza la hora ingresada por el usuario a `HH:mm:ss`.
  static String? normalizeTime(String input) {
    final m = RegExp(r'^\s*(\d{1,2})\s*[:.]\s*(\d{2})(?:\s*[:.]\s*(\d{2}))?\s*$').firstMatch(input);
    if (m == null) return null;
    final h = int.parse(m[1]!);
    final mi = int.parse(m[2]!);
    final s = int.parse(m[3] ?? '0');
    if (h > 23 || mi > 59 || s > 59) return null;
    return '${h.toString().padLeft(2, '0')}:${mi.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  /// Interpreta un importe escrito por el usuario (acepta coma o punto decimal).
  static int? parseMoney(String input) => AmountParser.parseToCents(input);

  static String monthLabel(int year, int month) {
    final s = DateFormat('MMMM yyyy', 'es_AR').format(DateTime(year, month));
    return s[0].toUpperCase() + s.substring(1);
  }

  static String shortMonthLabel(int year, int month) {
    final s = DateFormat('MMM yy', 'es_AR').format(DateTime(year, month)).replaceAll('.', '');
    return s[0].toUpperCase() + s.substring(1);
  }
}
