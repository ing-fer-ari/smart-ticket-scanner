import 'dart:math' as math;

/// Una línea de texto reconocida con su caja (coordenadas de la imagen).
class OcrLine {
  const OcrLine({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.corners = const [],
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  /// Esquinas en sentido horario empezando arriba-izquierda (si el motor las provee).
  final List<math.Point<double>> corners;

  double get height => bottom - top;
  double get width => right - left;
  double get centerY => (top + bottom) / 2;

  /// Ángulo de la línea en grados (0 = horizontal, 90 = texto vertical hacia abajo).
  double? get angleDegrees {
    if (corners.length < 2) return null;
    final a = corners[0];
    final b = corners[1];
    return math.atan2(b.y - a.y, b.x - a.x) * 180 / math.pi;
  }
}

/// Resultado del motor OCR.
class OcrResult {
  const OcrResult({required this.lines, required this.imageWidth, required this.imageHeight});

  final List<OcrLine> lines;
  final int imageWidth;
  final int imageHeight;

  String get fullText => lines.map((l) => l.text).join('\n');
  bool get isEmpty => lines.isEmpty;
}

/// Reconstrucción de renglones: ML Kit devuelve la etiqueta ("TOTAL") y el
/// importe como líneas separadas cuando están alejadas horizontalmente. Se
/// agrupan las líneas que comparten banda vertical y se ordenan de izquierda a
/// derecha.
class OcrRows {
  static List<String> group(List<OcrLine> lines) {
    if (lines.isEmpty) return const [];
    final sorted = [...lines]..sort((a, b) => a.centerY.compareTo(b.centerY));
    final rows = <List<OcrLine>>[];
    for (final line in sorted) {
      List<OcrLine>? target;
      for (final row in rows.reversed.take(3)) {
        if (_sameRow(row, line)) {
          target = row;
          break;
        }
      }
      if (target != null) {
        target.add(line);
      } else {
        rows.add([line]);
      }
    }
    for (final r in rows) {
      r.sort((a, b) => a.left.compareTo(b.left));
    }
    rows.sort((a, b) => _rowCenter(a).compareTo(_rowCenter(b)));
    return rows.map((r) => r.map((l) => l.text.trim()).where((t) => t.isNotEmpty).join('  ')).toList();
  }

  static double _rowCenter(List<OcrLine> r) => r.map((l) => l.centerY).reduce((a, b) => a + b) / r.length;

  static bool _sameRow(List<OcrLine> row, OcrLine line) {
    final top = row.map((l) => l.top).reduce(math.min);
    final bottom = row.map((l) => l.bottom).reduce(math.max);
    final h = math.min(bottom - top, line.height);
    if (h <= 0) return false;
    final overlap = math.min(bottom, line.bottom) - math.max(top, line.top);
    if (overlap / h < 0.5) return false;
    // No unir si se superponen horizontalmente (serían renglones distintos muy juntos).
    for (final l in row) {
      final hOverlap = math.min(l.right, line.right) - math.max(l.left, line.left);
      if (hOverlap > 0.3 * math.min(l.width, line.width)) return false;
    }
    return true;
  }

  /// Ángulo dominante del texto (mediana), o `null` si no hay datos.
  static double? dominantAngle(List<OcrLine> lines) {
    final angles = lines.where((l) => l.text.trim().length >= 3).map((l) => l.angleDegrees).whereType<double>().toList()
      ..sort();
    if (angles.isEmpty) return null;
    return angles[angles.length ~/ 2];
  }
}
