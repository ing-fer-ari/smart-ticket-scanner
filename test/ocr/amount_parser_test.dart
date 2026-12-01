import 'package:flutter_test/flutter_test.dart';
import 'package:smart_ticket_scanner/services/ocr/amount_parser.dart';
import 'package:smart_ticket_scanner/services/ocr/cuit.dart';
import 'package:smart_ticket_scanner/services/ocr/text_normalizer.dart';

void main() {
  group('AmountParser.parseToCents', () {
    final cases = <String, int?>{
      r'$ 15.250,50': 1525050,
      '15,250.50': 1525050,
      '15250.50': 1525050,
      '15250,50': 1525050,
      '15250,5': 1525050,
      '1.250': 125000,
      '1,250': 125000,
      '1.234.567,89': 123456789,
      '1,234,567.89': 123456789,
      '15250': 1525000,
      '0,500': 50,
      '0.99': 99,
      '-1.250,00': -125000,
      '12,345': 1234500,
      'abc': null,
      '': null,
    };
    cases.forEach((input, expected) {
      test('"$input" → $expected', () {
        expect(AmountParser.parseToCents(input), expected);
      });
    });
  });

  group('AmountParser.findAmounts', () {
    test('ignora fechas, horas, CUIT y porcentajes', () {
      final a = AmountParser.findAmounts('FECHA 12/03/2026 14:35 CUIT 30-50001091-2 IVA 21% 2.100,00');
      expect(a.map((e) => e.cents), [210000]);
    });
    test('detecta símbolo y decimales', () {
      final a = AmountParser.findAmounts(r'TOTAL $ 15.250,50');
      expect(a.single.cents, 1525050);
      expect(a.single.hasCurrencySymbol, isTrue);
      expect(a.single.hasDecimals, isTrue);
    });
    test('varios importes en un renglón', () {
      final a = AmountParser.findAmounts('2 x 1.500,00   3.000,00');
      expect(a.map((e) => e.cents), [200, 150000, 300000]);
    });
    test('ignora códigos de barra largos', () {
      final a = AmountParser.findAmounts('7790001234567 LECHE 1L 1.250,00');
      expect(a.map((e) => e.cents), [100, 125000]);
    });
  });

  group('TextNormalizer', () {
    test('corrige O por 0 en números', () {
      expect(TextNormalizer.fixDigits('TOTAL 1O.5OO,OO'), 'TOTAL 10.500,00');
    });
    test('no toca palabras', () {
      expect(TextNormalizer.fixDigits('SUBTOTAL SOLO BOLSA'), 'SUBTOTAL SOLO BOLSA');
    });
    test('mayúsculas sin acentos', () {
      expect(TextNormalizer.upper('Razón Social: Pañalera'), 'RAZON SOCIAL: PANALERA');
    });
  });

  group('Cuit', () {
    test('válidos', () {
      expect(Cuit.isValid('30-50001091-2'), isTrue);
      expect(Cuit.isValid('20-12345678-6'), isTrue);
      expect(Cuit.isValid('30715489623'), isTrue);
    });
    test('inválidos', () {
      expect(Cuit.isValid('30-50001091-3'), isFalse);
      expect(Cuit.isValid('12-34567890-1'), isFalse);
      expect(Cuit.isValid('123'), isFalse);
    });
    test('formato', () {
      expect(Cuit.format('30500010912'), '30-50001091-2');
    });
  });
}
