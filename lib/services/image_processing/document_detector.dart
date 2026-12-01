import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Cuatro esquinas normalizadas (0..1) en orden: arriba-izq, arriba-der, abajo-der, abajo-izq.
class Quad {
  const Quad(this.points);

  /// [x0,y0, x1,y1, x2,y2, x3,y3].
  final List<double> points;

  static const full = Quad([0, 0, 1, 0, 1, 1, 0, 1]);

  double x(int i) => points[i * 2];
  double y(int i) => points[i * 2 + 1];

  bool get isFull => this == full || points.asMap().entries.every((e) => (e.value - full.points[e.key]).abs() < 0.01);

  Quad copyWithPoint(int i, double x, double y) {
    final p = [...points];
    p[i * 2] = x.clamp(0.0, 1.0);
    p[i * 2 + 1] = y.clamp(0.0, 1.0);
    return Quad(p);
  }

  /// Área del cuadrilátero (fórmula del polígono), en unidades normalizadas.
  double get area {
    var a = 0.0;
    for (var i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      a += x(i) * y(j) - x(j) * y(i);
    }
    return a.abs() / 2;
  }

  /// Convexo y con orientación correcta.
  bool get isConvex {
    double? sign;
    for (var i = 0; i < 4; i++) {
      final ax = x((i + 1) % 4) - x(i), ay = y((i + 1) % 4) - y(i);
      final bx = x((i + 2) % 4) - x((i + 1) % 4), by = y((i + 2) % 4) - y((i + 1) % 4);
      final cross = ax * by - ay * bx;
      if (cross.abs() < 1e-9) return false;
      sign ??= cross.sign;
      if (cross.sign != sign) return false;
    }
    return true;
  }

  List<double> toJson() => points;
  static Quad? fromJson(Object? j) {
    if (j is! List || j.length != 8) return null;
    return Quad(j.map((e) => (e as num).toDouble()).toList());
  }
}

/// Detección automática del borde del comprobante: el papel suele ser la región
/// clara más grande. Se umbraliza con Otsu, se toma la componente conexa más
/// grande y se estiman sus cuatro esquinas extremas.
class DocumentDetector {
  static Quad? detect(img.Image src) {
    const target = 360;
    final scale = target / (src.width > src.height ? src.width : src.height);
    final small = scale < 1
        ? img.copyResize(src, width: (src.width * scale).round(), height: (src.height * scale).round())
        : src;
    final w = small.width, h = small.height;
    if (w < 20 || h < 20) return null;

    final gray = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = small.getPixel(x, y);
        gray[y * w + x] = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round().clamp(0, 255);
      }
    }
    final t = otsuThreshold(gray);

    // Componente conexa clara más grande (4-vecindad).
    final labels = Int32List(w * h);
    final queue = Int32List(w * h);
    var bestLabel = 0, bestSize = 0, label = 0;
    for (var i = 0; i < w * h; i++) {
      if (labels[i] != 0 || gray[i] <= t) continue;
      label++;
      var head = 0, tail = 0, size = 0;
      queue[tail++] = i;
      labels[i] = label;
      while (head < tail) {
        final idx = queue[head++];
        size++;
        final x = idx % w, y = idx ~/ w;
        void visit(int n) {
          if (labels[n] == 0 && gray[n] > t) {
            labels[n] = label;
            queue[tail++] = n;
          }
        }

        if (x > 0) visit(idx - 1);
        if (x < w - 1) visit(idx + 1);
        if (y > 0) visit(idx - w);
        if (y < h - 1) visit(idx + w);
      }
      if (size > bestSize) {
        bestSize = size;
        bestLabel = label;
      }
    }
    final ratio = bestSize / (w * h);
    if (bestLabel == 0 || ratio < 0.12 || ratio > 0.97) return null;

    // Esquinas extremas: min(x+y), max(x-y), max(x+y), min(x-y).
    var tl = 1 << 30, br = -(1 << 30), tr = -(1 << 30), bl = 1 << 30;
    var tlI = 0, brI = 0, trI = 0, blI = 0;
    for (var i = 0; i < w * h; i++) {
      if (labels[i] != bestLabel) continue;
      final x = i % w, y = i ~/ w;
      final s = x + y, d = x - y;
      if (s < tl) {
        tl = s;
        tlI = i;
      }
      if (s > br) {
        br = s;
        brI = i;
      }
      if (d > tr) {
        tr = d;
        trI = i;
      }
      if (d < bl) {
        bl = d;
        blI = i;
      }
    }
    List<double> pt(int i) => [(i % w) / (w - 1), (i ~/ w) / (h - 1)];
    final q = Quad([...pt(tlI), ...pt(trI), ...pt(brI), ...pt(blI)]);
    if (!q.isConvex || q.area < 0.1) return null;
    return q;
  }

  /// Umbral de Otsu sobre un histograma de 256 niveles.
  static int otsuThreshold(Uint8List gray) {
    final hist = List<int>.filled(256, 0);
    for (final v in gray) {
      hist[v]++;
    }
    final total = gray.length;
    var sum = 0.0;
    for (var i = 0; i < 256; i++) {
      sum += i * hist[i];
    }
    var sumB = 0.0, wB = 0, maxVar = 0.0, threshold = 127;
    for (var i = 0; i < 256; i++) {
      wB += hist[i];
      if (wB == 0) continue;
      final wF = total - wB;
      if (wF == 0) break;
      sumB += i * hist[i];
      final mB = sumB / wB;
      final mF = (sum - sumB) / wF;
      final between = wB * wF * (mB - mF) * (mB - mF);
      if (between > maxVar) {
        maxVar = between;
        threshold = i;
      }
    }
    return threshold;
  }
}
