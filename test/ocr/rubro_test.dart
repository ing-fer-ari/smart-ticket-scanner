import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_ticket_scanner/models/app_settings.dart';
import 'package:smart_ticket_scanner/models/receipt.dart';
import 'package:smart_ticket_scanner/services/export/expense_report.dart';
import 'package:smart_ticket_scanner/services/ocr/receipt_parser.dart';

void main() {
  group('Rubro detectado por el contenido del ticket', () {
    String? rubro(List<String> lines) => ReceiptParser(now: DateTime(2026, 6, 30)).parse(lines).category;

    test('combustible', () {
      expect(rubro(['YPF', 'INFINIA NAFTA', 'LITROS 38,450', 'IMPORTE \$ 53.407,05']), 'Combustible');
    });
    test('estacionamiento', () {
      expect(
        rubro(['ESTACIONAMIENTO CEMIC', 'PATENTE AB123CD', 'INGRESO 08:15', 'EGRESO 12:40', 'TOTAL \$ 19.200,00']),
        'Estacionamiento',
      );
    });
    test('peaje', () {
      expect(
        rubro(['AUSA AUTOPISTAS URBANAS', 'ESTACION DE PEAJE DELLEPIANE', 'CATEGORIA 2', 'TOTAL \$ 1.800,00']),
        'Peajes',
      );
    });
    test('alojamiento', () {
      expect(
        rubro(['HOTEL DEL COMAHUE', 'HABITACION 214', 'CHECK-IN 23/06/2026', 'TOTAL \$ 90.000,00']),
        'Alojamiento',
      );
    });
    test('transporte', () {
      expect(rubro(['RADIO TAXI PREMIUM', 'ORIGEN CEMIC DESTINO AEP', 'TOTAL \$ 12.500,00']), 'Transporte');
    });
    test('viajes', () {
      expect(
        rubro(['AEROLINEAS ARGENTINAS', 'VUELO AR1650 AEP-NQN', 'TASA AEROPORTUARIA', 'TOTAL \$ 366.751,16']),
        'Viajes',
      );
    });
    test('restaurante', () {
      expect(rubro(['LA PARRILLA DE DON JOSE', 'MESA 12 MOZO: CARLOS', 'TOTAL A PAGAR \$ 39.500,00']), 'Gastronomía');
    });
    test('una calle "Pasaje" no es un viaje', () {
      expect(rubro(['KIOSCO EL SOL', 'PASAJE SAN LORENZO 123', 'TOTAL \$ 1.200,00']), isNot('Viajes'));
    });
  });

  group('Item del informe', () {
    Receipt r(String? category, {String? time, String merchant = 'Comercio'}) => Receipt(
      id: 'x',
      merchant: merchant,
      category: category,
      time: time,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    test('es el rubro', () {
      expect(ExpenseReport.itemFor(r('Combustible')), 'Combustible');
      expect(ExpenseReport.itemFor(r('Estacionamiento')), 'Estacionamiento');
    });
    test('en gastronomía, la comida según la hora', () {
      expect(ExpenseReport.itemFor(r('Gastronomía', time: '08:30:00')), 'Desayuno');
      expect(ExpenseReport.itemFor(r('Gastronomía', time: '13:10:00')), 'Almuerzo');
      expect(ExpenseReport.itemFor(r('Gastronomía', time: '17:45:00')), 'Merienda');
      expect(ExpenseReport.itemFor(r('Gastronomía', time: '22:31:00')), 'Cena');
      expect(ExpenseReport.itemFor(r('Gastronomía')), 'Gastronomía');
    });
    test('sin rubro queda el comercio', () {
      expect(ExpenseReport.itemFor(r(null, merchant: 'YPF')), 'YPF');
    });
  });

  test('configuración guardada antes suma los rubros nuevos y TC CORPO, y recuerda el último método', () {
    final old = AppSettings.defaults().toJson()
      ..['version'] = 1
      ..['categories'] = ['Combustible', 'Otros']
      ..['paymentMethods'] = ['Efectivo'];
    final migrated = AppSettings.fromJson(jsonDecode(jsonEncode(old)) as Map<String, Object?>);
    expect(migrated.categories, ['Combustible', 'Otros', 'Alojamiento', 'Viajes', 'Estacionamiento', 'Peajes']);
    expect(migrated.paymentMethods, ['Efectivo', 'TC CORPO']);

    final current = AppSettings.defaults().copyWith(categories: ['Combustible'], lastPaymentMethod: 'TC CORPO');
    final back = AppSettings.fromJson(jsonDecode(jsonEncode(current.toJson())) as Map<String, Object?>);
    expect(back.categories, ['Combustible']); // en la versión actual no se agrega nada
    expect(back.lastPaymentMethod, 'TC CORPO');
  });
}
