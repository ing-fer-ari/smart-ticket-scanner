import 'package:flutter_test/flutter_test.dart';
import 'package:smart_ticket_scanner/models/receipt_field.dart';
import 'package:smart_ticket_scanner/services/ocr/ocr_models.dart';
import 'package:smart_ticket_scanner/services/ocr/receipt_parser.dart';

List<String> lines(String s) => s.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

void main() {
  final parser = ReceiptParser(now: DateTime(2026, 11, 30));

  test('supermercado: total con descuentos, efectivo y vuelto', () {
    final r = parser.parse(
      lines('''
      INC S.A.
      CARREFOUR
      C.U.I.T. Nro.: 30-68731043-4
      AV. CABILDO 2280 CABA
      IVA RESPONSABLE INSCRIPTO
      A CONSUMIDOR FINAL
      TIQUE FACTURA B   Nro. 00045-00123456
      FECHA 14/11/2026   HORA 18:42:07
      LECHE ENTERA 1L   2 x 1.250,00   2.500,00
      PAN LACTAL 500G   3.890,50
      YERBA MATE 1KG   7.200,00
      SUBTOTAL   13.590,50
      DESCUENTO PROMO   -1.000,00
      TOTAL   \$ 12.590,50
      EFECTIVO   20.000,00
      SU VUELTO   7.409,50
      IVA CONTENIDO   2.185,13
      CANTIDAD DE ARTICULOS: 4
    '''),
    );
    expect(r.amountCents, 1259050);
    expect(r.confidence[ReceiptField.amount], greaterThanOrEqualTo(0.85));
    expect(r.date, DateTime(2026, 11, 14));
    expect(r.time, '18:42:07');
    expect(r.cuit, '30-68731043-4');
    expect(r.receiptNumber, '00045-00123456');
    expect(r.receiptType, 'Tique Factura B');
    expect(r.merchant, 'Carrefour');
    expect(r.paymentMethod, 'Efectivo');
    expect(r.vatCents, 218513);
    expect(r.currency, 'ARS');
    expect(r.category, 'Supermercado');
  });

  test('estación de servicio: importe, litros y precio por litro', () {
    final r = parser.parse(
      lines('''
      YPF
      OPESSA S.A.
      CUIT 30-71548962-3
      Estacion de Servicio Ruta 2 Km 40
      TIQUE   P.V. Nro 0007   Nro T. 00098765
      Fecha: 03-11-26   Hora: 07:15
      INFINIA NAFTA
      42,350 LTS x 1.489,00 \$/L
      IMPORTE   63.059,15
      TARJETA DEBITO VISA   63.059,15
    '''),
    );
    expect(r.amountCents, 6305915);
    expect(r.date, DateTime(2026, 11, 3));
    expect(r.time, '07:15:00');
    expect(r.merchant, 'YPF');
    expect(r.category, 'Combustible');
    expect(r.paymentMethod, 'Tarjeta de débito');
    expect(r.receiptNumber, '0007-00098765');
    expect(r.cuit, '30-71548962-3');
  });

  test('restaurante: no confunde propina sugerida con el total', () {
    final r = parser.parse(
      lines('''
      LA PARRILLA DE DON JUAN
      Mesa: 12   Mozo: Carlos   Cubiertos: 2
      Fecha 21/11/2026 22:10
      BIFE DE CHORIZO   2 x 18.500,00   37.000,00
      CUBIERTO   2 x 1.500,00   3.000,00
      VINO MALBEC   12.000,00
      TOTAL   52.000,00
      PROPINA SUGERIDA 10%   5.200,00
      TOTAL CON PROPINA   57.200,00
      DOCUMENTO NO VALIDO COMO FACTURA
    '''),
    );
    expect(r.amountCents, 5200000);
    expect(r.category, 'Gastronomía');
    expect(r.receiptType, 'Ticket no fiscal');
    expect(r.merchant, 'LA PARRILLA DE DON JUAN');
  });

  test('factura A electrónica: importe total vs neto + IVA', () {
    final r = parser.parse(
      lines('''
      ORIGINAL
      A
      FACTURA
      COD. 01
      Razón Social: Servicios Informáticos del Sur SRL
      Punto de Venta: 00003   Comp. Nro: 00001234
      Fecha de Emisión: 05/10/2026
      CUIT: 30-50001091-2
      Ingresos Brutos: 901-123456-7
      Fecha de Inicio de Actividades: 01/03/2015
      CUIT: 20-12345678-6
      Apellido y Nombre / Razón Social: Juan Perez
      Condición de venta: Contado
      Subtotal: \$ 100.000,00
      Importe Neto Gravado: \$ 100.000,00
      IVA 21%: \$ 21.000,00
      Importe Otros Tributos: \$ 0,00
      Importe Total: \$ 121.000,00
      CAE N°: 76123456789012   Fecha de Vto. de CAE: 15/10/2026
    '''),
    );
    expect(r.amountCents, 12100000);
    expect(r.confidence[ReceiptField.amount], greaterThanOrEqualTo(0.9));
    expect(r.vatCents, 2100000);
    expect(r.date, DateTime(2026, 10, 5));
    expect(r.cuit, '30-50001091-2');
    expect(r.receiptNumber, '00003-00001234');
    expect(r.receiptType, 'Factura A');
    expect(r.merchant, 'Servicios Informáticos del Sur SRL');
  });

  test('factura C (monotributo) sin IVA y formato con punto decimal', () {
    final r = parser.parse(
      lines('''
      KIOSCO EL PASO
      de Maria Gomez
      FACTURA C
      Nro 0002-00004567
      CUIT 27-28765432-9
      Responsable Monotributo
      Fecha 28/11/2026
      Alfajor x3   4,500.00
      Gaseosa 2.25L   3,200.00
      TOTAL   7,700.00
      Mercado Pago QR
    '''),
    );
    expect(r.amountCents, 770000);
    expect(r.vatCents, isNull);
    expect(r.receiptType, 'Factura C');
    expect(r.receiptNumber, '0002-00004567');
    expect(r.paymentMethod, 'Mercado Pago / QR');
    expect(r.merchant, 'KIOSCO EL PASO');
  });

  test('etiqueta TOTAL y valor en renglones separados', () {
    final r = parser.parse(
      lines('''
      FARMACIA CENTRAL SRL
      15/11/2026 10:20
      IBUPROFENO 400   5.300,00
      PROTECTOR SOLAR   18.750,00
      TOTAL A PAGAR
      \$ 24.050,00
      TARJETA CREDITO MASTERCARD 1 CUOTA
    '''),
    );
    expect(r.amountCents, 2405000);
    expect(r.category, 'Farmacia y salud');
    expect(r.paymentMethod, 'Tarjeta de crédito');
  });

  test('sin palabra TOTAL: el importe queda como dudoso', () {
    final r = parser.parse(
      lines('''
      COMERCIO X
      01/11/2026
      ARTICULO   1.000,00
      OTRO   2.000,00
      3.000,00
    '''),
    );
    expect(r.amountCents, 300000);
    expect(r.confidence[ReceiptField.amount]!, lessThan(0.7));
  });

  test('importes sin símbolo ni decimales', () {
    final r = parser.parse(
      lines('''
      DESPENSA LOS AMIGOS
      FECHA 10/11/2026
      TOTAL 8500
    '''),
    );
    expect(r.amountCents, 850000);
  });

  test('moneda en dólares', () {
    final r = parser.parse(
      lines('''
      DUTY FREE SHOP
      12/09/2026
      TOTAL USD 125.50
    '''),
    );
    expect(r.currency, 'USD');
    expect(r.amountCents, 12550);
  });

  test('fecha con mes en texto', () {
    final r = parser.parse(
      lines('''
      CAFE DEL CENTRO
      5 de Nov de 2026  09:12
      TOTAL 4.500,00
    '''),
    );
    expect(r.date, DateTime(2026, 11, 5));
    expect(r.time, '09:12:00');
  });

  test('no toma el horario de atención como hora', () {
    final r = parser.parse(
      lines('''
      FERRETERIA LOPEZ
      Horario de atencion: 08:00 a 18:00
      Fecha 02/11/2026 Hora 16:45
      TOTAL 12.000,00
    '''),
    );
    expect(r.time, '16:45:00');
  });

  test('ticket vacío', () {
    final r = parser.parse(const []);
    expect(r.amountCents, isNull);
    expect(r.confidence, isEmpty);
  });

  group('OcrRows.group', () {
    test('une etiqueta e importe del mismo renglón', () {
      final rows = OcrRows.group(const [
        OcrLine(text: 'TOTAL', left: 10, top: 500, right: 80, bottom: 520),
        OcrLine(text: r'$ 12.590,50', left: 300, top: 502, right: 400, bottom: 522),
        OcrLine(text: 'SUBTOTAL', left: 10, top: 470, right: 100, bottom: 490),
        OcrLine(text: '13.590,50', left: 300, top: 471, right: 400, bottom: 491),
      ]);
      expect(rows, ['SUBTOTAL  13.590,50', r'TOTAL  $ 12.590,50']);
    });
  });
}
