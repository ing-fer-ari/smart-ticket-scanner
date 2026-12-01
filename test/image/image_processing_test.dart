import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:smart_ticket_scanner/services/image_processing/document_detector.dart';
import 'package:smart_ticket_scanner/services/image_processing/image_processor.dart';
import 'package:smart_ticket_scanner/services/ocr/ocr_models.dart';

/// Foto sintética: fondo oscuro con un "ticket" blanco inclinado.
img.Image _photo() {
  final im = img.Image(width: 800, height: 1000);
  img.fill(im, color: img.ColorRgb8(40, 45, 50));
  img.fillPolygon(
    im,
    vertices: [img.Point(220, 120), img.Point(600, 160), img.Point(560, 900), img.Point(180, 860)],
    color: img.ColorRgb8(245, 245, 240),
  );
  return im;
}

void main() {
  test('detecta las cuatro esquinas del comprobante', () {
    final q = DocumentDetector.detect(_photo());
    expect(q, isNotNull);
    const expected = [220 / 799, 120 / 999, 600 / 799, 160 / 999, 560 / 799, 900 / 999, 180 / 799, 860 / 999];
    for (var i = 0; i < 8; i++) {
      expect(q!.points[i], closeTo(expected[i], 0.03), reason: 'coordenada $i');
    }
    expect(q!.isConvex, isTrue);
  });

  test('sin documento visible no sugiere recorte', () {
    final im = img.Image(width: 400, height: 400);
    img.fill(im, color: img.ColorRgb8(200, 200, 200));
    expect(DocumentDetector.detect(im), isNull);
  });

  test('corrección de perspectiva produce un rectángulo del tamaño del papel', () {
    final q = DocumentDetector.detect(_photo())!;
    final out = ImageProcessor.rectify(_photo(), q);
    expect(out.width, inInclusiveRange(370, 395));
    expect(out.height, inInclusiveRange(730, 760));
    // El centro debe ser papel (claro).
    final c = out.getPixel(out.width ~/ 2, out.height ~/ 2);
    expect(c.r, greaterThan(200));
  });

  test('mejora: escala de grises con contraste estirado', () {
    final im = img.Image(width: 1000, height: 200);
    img.fill(im, color: img.ColorRgb8(120, 120, 120));
    img.fillRect(im, x1: 100, y1: 50, x2: 900, y2: 150, color: img.ColorRgb8(140, 140, 140));
    final out = ImageProcessor.enhanceImage(im);
    final bg = out.getPixel(20, 20).r;
    final fg = out.getPixel(500, 100).r;
    expect(fg - bg, greaterThan(100));
    final p = out.getPixel(500, 100);
    expect(p.r, p.g);
  });

  test('ángulo dominante del texto', () {
    // Foto girada 90°: el texto corre hacia abajo.
    final vertical = [
      for (var i = 0; i < 3; i++)
        OcrLine(
          text: 'TOTAL 1.000',
          left: 0,
          top: 0,
          right: 10,
          bottom: 100,
          corners: [
            math.Point(50.0 + i * 20, 0),
            math.Point(50.0 + i * 20, 100),
            math.Point(40.0 + i * 20, 100),
            math.Point(40.0 + i * 20, 0),
          ],
        ),
    ];
    expect(OcrRows.dominantAngle(vertical), closeTo(90, 0.1));
    expect(OcrRows.dominantAngle(const [OcrLine(text: 'SIN ESQUINAS', left: 0, top: 0, right: 1, bottom: 1)]), isNull);
  });
}
