// Genera fotos sintéticas de tickets argentinos para probar la app en un emulador.
// Uso: dart run tool/sample_tickets.dart <carpeta_destino>
import 'dart:io';

import 'package:image/image.dart' as img;

const _tickets = <String, List<String>>{
  'ticket_supermercado.jpg': [
    '      SUPERMERCADO EL CEIBO',
    '    EL CEIBO DISTRIBUIDORA S.A.',
    '   AV. RIVADAVIA 4520 - C.A.B.A.',
    '     CUIT: 30-71234567-6',
    '    IVA RESPONSABLE INSCRIPTO',
    '-----------------------------------',
    'TIQUE FACTURA B',
    'P.V. 0004   NRO. 00012345',
    'FECHA 14/11/2026    HORA 18:42:10',
    '-----------------------------------',
    'LECHE ENTERA 1L        2 x 1.450,00',
    '                          2.900,00',
    'PAN LACTAL 550G           3.250,50',
    'YERBA MATE 1KG            5.800,00',
    'ACEITE GIRASOL 1.5L       4.300,00',
    'QUESO CREMOSO 0.450KG     6.120,00',
    'DETERGENTE 750ML          2.480,00',
    '-----------------------------------',
    'SUBTOTAL                 24.850,50',
    'DESCUENTO 2DA UNIDAD     -1.600,00',
    '-----------------------------------',
    'TOTAL                \$   23.250,50',
    '-----------------------------------',
    'TARJETA DEBITO VISA      23.250,50',
    'IVA CONTENIDO             4.035,21',
    '',
    '      GRACIAS POR SU COMPRA',
  ],
  'ticket_ypf.jpg': [
    '              YPF',
    '   SERVICENTRO LOS ALAMOS S.R.L.',
    '   RUTA 8 KM 52 - PILAR - BS.AS.',
    '     CUIT: 30-70987654-1',
    '-----------------------------------',
    'FACTURA B     0012-00098765',
    'FECHA: 21-11-2026  HORA: 07:15',
    '-----------------------------------',
    'INFINIA NAFTA',
    'LITROS              38,450',
    'PRECIO UNITARIO    1.389,00',
    '-----------------------------------',
    'IMPORTE           \$ 53.407,05',
    '-----------------------------------',
    'PAGO: MERCADO PAGO QR',
    '',
    '   CONSUMIDOR FINAL',
  ],
  'ticket_restaurante.jpg': [
    '      LA PARRILLA DE DON JOSE',
    '        GASTRONOMIA DEL SUR SRL',
    '     CUIT 33-71555444-9',
    '   HUMBERTO PRIMO 980 - SAN TELMO',
    '-----------------------------------',
    'FACTURA A   N 0003-00004521',
    'FECHA 28/11/2026  22:31',
    'MESA 12   MOZO: CARLOS',
    '-----------------------------------',
    '1 BIFE DE CHORIZO         18.500,00',
    '1 PROVOLETA                7.200,00',
    '2 COPA VINO MALBEC         9.000,00',
    '1 FLAN CASERO              4.800,00',
    '-----------------------------------',
    'NETO GRAVADO              32.231,40',
    'IVA 21%                    6.768,60',
    'TOTAL A PAGAR         \$ 39.500,00',
    '-----------------------------------',
    'PROPINA SUGERIDA 10%       3.950,00',
    'EFECTIVO                  50.000,00',
    'SU VUELTO                 10.500,00',
  ],
};

void main(List<String> args) {
  final out = Directory(args.isEmpty ? 'sample_tickets' : args.first)..createSync(recursive: true);
  var seed = 0;
  _tickets.forEach((name, lines) {
    seed++;
    final font = img.arial24;
    const lineH = 30;
    final paper = img.Image(width: 470, height: 40 + lines.length * lineH + 30);
    img.fill(paper, color: img.ColorRgb8(250, 248, 240));
    for (var i = 0; i < lines.length; i++) {
      img.drawString(paper, lines[i], font: font, x: 14, y: 30 + i * lineH, color: img.ColorRgb8(30, 30, 35));
    }
    // Texto más grande (como una foto de cerca) y un leve giro, sobre una mesa oscura.
    final big = img.copyResize(paper, width: paper.width * 2, interpolation: img.Interpolation.cubic);
    final tilted = img.copyRotate(big, angle: seed.isEven ? -3 : 2.5, interpolation: img.Interpolation.cubic);
    final photo = img.Image(width: tilted.width + 260, height: tilted.height + 300);
    img.fill(photo, color: img.ColorRgb8(70 + seed * 10, 55, 45));
    img.compositeImage(photo, tilted, dstX: 130, dstY: 150);
    File('${out.path}/$name').writeAsBytesSync(img.encodeJpg(photo, quality: 90));
    stdout.writeln('${out.path}/$name  ${photo.width}x${photo.height}');
  });
}
