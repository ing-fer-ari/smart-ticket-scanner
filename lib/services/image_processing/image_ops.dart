import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'document_detector.dart';

/// Operaciones de imagen en Dart puro, sin archivos ni isolates: sirven igual en el
/// teléfono (dentro de [ImageProcessor]) y en la versión web.
class ImageOps {
  static const maxSide = 2000;

  /// Corrección de perspectiva: lleva el cuadrilátero a un rectángulo.
  static img.Image rectify(img.Image src, Quad q) {
    double px(int i) => q.x(i) * (src.width - 1);
    double py(int i) => q.y(i) * (src.height - 1);
    double dist(int a, int b) => math.sqrt(math.pow(px(a) - px(b), 2) + math.pow(py(a) - py(b), 2));
    var outW = math.max(dist(0, 1), dist(3, 2)).round();
    var outH = math.max(dist(0, 3), dist(1, 2)).round();
    outW = outW.clamp(50, maxSide);
    outH = outH.clamp(50, maxSide * 2);
    return img.copyRectify(
      src,
      topLeft: img.Point(px(0), py(0)),
      topRight: img.Point(px(1), py(1)),
      bottomRight: img.Point(px(2), py(2)),
      bottomLeft: img.Point(px(3), py(3)),
      interpolation: img.Interpolation.linear,
      toImage: img.Image(width: outW, height: outH),
    );
  }

  /// Escala de grises, reducción de ruido, estiramiento de contraste y enfoque.
  static img.Image enhanceImage(img.Image src) {
    var im = src;
    // Texto demasiado chico: se amplía para que el OCR distinga los caracteres.
    if (im.width < 900) {
      im = img.copyResize(im, width: 900, interpolation: img.Interpolation.cubic);
    }
    im = img.grayscale(im);
    im = img.gaussianBlur(im, radius: 1); // reducción de ruido
    im = stretchContrast(im);
    im = img.convolution(im, filter: const [0, -1, 0, -1, 5, -1, 0, -1, 0]); // enfoque
    return im;
  }

  /// Estira el histograma de luminancia entre los percentiles 1 y 99.
  static img.Image stretchContrast(img.Image im) {
    final hist = List<int>.filled(256, 0);
    for (final p in im) {
      hist[p.r.toInt().clamp(0, 255)]++;
    }
    final total = im.width * im.height;
    int percentile(double pct) {
      final target = total * pct;
      var acc = 0;
      for (var i = 0; i < 256; i++) {
        acc += hist[i];
        if (acc >= target) return i;
      }
      return 255;
    }

    final lo = percentile(0.01);
    final hi = percentile(0.99);
    if (hi - lo < 10) return im;
    final lut = Uint8List(256);
    for (var i = 0; i < 256; i++) {
      lut[i] = (((i - lo) * 255) / (hi - lo)).round().clamp(0, 255);
    }
    for (final p in im) {
      final v = lut[p.r.toInt().clamp(0, 255)];
      p
        ..r = v
        ..g = v
        ..b = v;
    }
    return im;
  }

  static img.Image limit(img.Image im, int max) {
    final longest = math.max(im.width, im.height);
    if (longest <= max) return im;
    final s = max / longest;
    return img.copyResize(
      im,
      width: (im.width * s).round(),
      height: (im.height * s).round(),
      interpolation: img.Interpolation.average,
    );
  }
}
