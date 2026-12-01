import 'package:material_ui/material_ui.dart';

import '../../services/export/report_template.dart';

/// La planilla del informe dibujada como en Excel (mismos colores, bordes, celdas combinadas y
/// logo), con letras de columna y números de fila, zoom con dos dedos y celdas que se tocan para
/// editarlas.
class ReportSheetView extends StatefulWidget {
  const ReportSheetView({
    super.key,
    required this.rows,
    this.edited = const {},
    this.issues = const {},
    this.onTapCell,
    this.logoAsset = 'assets/images/altona_logo.png',
  });

  final List<List<String>> rows;

  /// Celdas corregidas a mano (se marcan en azul).
  final Set<(int, int)> edited;

  /// Celdas con algo para revisar (se marcan en naranja).
  final Set<(int, int)> issues;

  final void Function(int row, int col)? onTapCell;
  final String? logoAsset;

  @override
  State<ReportSheetView> createState() => _ReportSheetViewState();
}

class _ReportSheetViewState extends State<ReportSheetView> {
  static const _headerH = 20.0;
  static const _headerW = 34.0;
  static const _headBg = Color(0xFFF1F1F1);
  static const _headLine = Color(0xFFD0D0D0);
  static const _editedTint = Color(0x553D7BD9);
  static const _issueLine = Color(0xFFE8740C);

  final _controller = TransformationController();
  double? _fittedFor;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Al abrir, la hoja entra a lo ancho de la pantalla.
  void _fit(double viewport, double sheetWidth) {
    if (_fittedFor == viewport) return;
    _fittedFor = viewport;
    final s = (viewport / sheetWidth).clamp(0.2, 1.5);
    _controller.value = Matrix4.diagonal3Values(s, s, 1);
  }

  static Color _c(int argb) => Color(argb);

  BorderSide _side(TSide? s) =>
      s == null ? BorderSide.none : BorderSide(color: _c(s.color), width: s.style == 'hair' ? 0.5 : 1);

  @override
  Widget build(BuildContext context) {
    final sheet = ReportSheet(widget.rows);
    final geo = SheetGeometry(sheet);
    final boxes = geo.boxes();
    final totalW = _headerW + geo.width;
    final totalH = _headerH + geo.height;

    final layers = <Widget>[
      // Encabezados de columnas y filas, como en una planilla.
      Positioned(
        left: 0,
        top: 0,
        width: totalW,
        height: _headerH,
        child: const ColoredBox(color: _headBg),
      ),
      Positioned(
        left: 0,
        top: 0,
        width: _headerW,
        height: totalH,
        child: const ColoredBox(color: _headBg),
      ),
      for (var c = 0; c < ReportSheet.columnCount; c++)
        Positioned(
          left: _headerW + geo.xs[c],
          top: 0,
          width: geo.xs[c + 1] - geo.xs[c],
          height: _headerH,
          child: Container(
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              border: Border(
                right: BorderSide(color: _headLine),
                bottom: BorderSide(color: _headLine),
              ),
            ),
            child: Text(colName(c), style: const TextStyle(fontSize: 11, color: Color(0xFF555555))),
          ),
        ),
      for (var r = 0; r < sheet.rowCount; r++)
        Positioned(
          left: 0,
          top: _headerH + geo.ys[r],
          width: _headerW,
          height: geo.ys[r + 1] - geo.ys[r],
          child: Container(
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              border: Border(
                right: BorderSide(color: _headLine),
                bottom: BorderSide(color: _headLine),
              ),
            ),
            child: FittedBox(
              child: Text('${r + 1}', style: const TextStyle(fontSize: 10, color: Color(0xFF555555))),
            ),
          ),
        ),
    ];

    Positioned at(double left, double top, double width, double height, Widget child) =>
        Positioned(left: _headerW + left, top: _headerH + top, width: width, height: height, child: child);

    // Rellenos.
    for (final b in boxes) {
      final fill = sheet.xf(b.r, b.c).fillColor;
      if (fill != null) layers.add(at(b.left, b.top, b.width, b.height, ColoredBox(color: _c(fill))));
      if (widget.edited.contains((b.r, b.c))) {
        layers.add(at(b.left, b.top, b.width, b.height, const ColoredBox(color: _editedTint)));
      }
    }
    // Textos (los que no se ajustan se extienden sobre las celdas vacías de la derecha, como en Excel).
    for (final b in boxes) {
      final text = sheet.display(b.r, b.c);
      if (text.isEmpty) continue;
      final xf = sheet.xf(b.r, b.c);
      final font = xf.fontData;
      final amount = sheet.isAmountCell(b.r, b.c);
      final h = switch (xf.h) {
        HAlign.center => 0.0,
        HAlign.right => 1.0,
        HAlign.left => -1.0,
        HAlign.general => amount ? 1.0 : -1.0,
      };
      final v = switch (xf.v) {
        VAlign.top => -1.0,
        VAlign.center => 0.0,
        VAlign.bottom => 1.0,
      };
      final width = h < 0 && !xf.wrap ? geo.overflowWidth(b) : b.width;
      final px = font.size * 96 / 72;
      final multiLine = xf.wrap && b.height >= px * 2.4;
      final style = TextStyle(
        fontSize: px,
        height: 1.15,
        color: _c(font.color),
        fontWeight: font.bold ? FontWeight.w700 : FontWeight.w400,
        fontStyle: font.italic ? FontStyle.italic : FontStyle.normal,
        decoration: font.underline ? TextDecoration.underline : null,
        decorationColor: _c(font.color),
      );
      final align = h == 0 ? TextAlign.center : (h > 0 ? TextAlign.right : TextAlign.left);
      final child = multiLine
          ? Text(text, style: style, textAlign: align, maxLines: 3, overflow: TextOverflow.clip)
          : FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment(h, v),
              child: Text(text, style: style, textAlign: align, maxLines: 1, softWrap: false),
            );
      layers.add(
        at(
          b.left,
          b.top,
          width,
          b.height,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Align(alignment: Alignment(h, v), child: child),
          ),
        ),
      );
    }
    // Bordes encima de todo.
    for (final b in boxes) {
      final br = b.border;
      if (br.left == null && br.right == null && br.top == null && br.bottom == null) continue;
      layers.add(
        at(
          b.left,
          b.top,
          b.width,
          b.height,
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                left: _side(br.left),
                right: _side(br.right),
                top: _side(br.top),
                bottom: _side(br.bottom),
              ),
            ),
          ),
        ),
      );
    }
    final logo = widget.logoAsset;
    if (logo != null) {
      final l = geo.logoBox;
      layers.add(at(l.left, l.top, l.width, l.height, Image.asset(logo, fit: BoxFit.contain)));
    }
    // Celdas para revisar y zonas táctiles.
    for (final b in boxes) {
      if (widget.issues.contains((b.r, b.c))) {
        layers.add(
          at(
            b.left - 1,
            b.top - 1,
            b.width + 2,
            b.height + 2,
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(border: Border.all(color: _issueLine, width: 2)),
              ),
            ),
          ),
        );
      }
      if (widget.onTapCell != null) {
        layers.add(
          at(
            b.left,
            b.top,
            b.width,
            b.height,
            GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => widget.onTapCell!(b.r, b.c)),
          ),
        );
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        _fit(constraints.maxWidth, totalW);
        return ColoredBox(
          color: const Color(0xFFE6E6E6),
          child: InteractiveViewer(
            transformationController: _controller,
            constrained: false,
            minScale: 0.2,
            maxScale: 5,
            boundaryMargin: const EdgeInsets.all(200),
            child: Container(
              width: totalW,
              height: totalH,
              color: Colors.white,
              child: Stack(clipBehavior: Clip.none, children: layers),
            ),
          ),
        );
      },
    );
  }
}
