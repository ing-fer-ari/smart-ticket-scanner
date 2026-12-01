import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../models/draft_receipt.dart';
import '../../services/image_processing/document_detector.dart';
import '../../widgets/common.dart';
import '../../widgets/vfs_image.dart';

/// Recorte manual con cuatro esquinas (corrección de perspectiva) y rotación.
/// Al confirmar procesa la imagen (mejora + OCR) y devuelve el borrador procesado.
class CropScreen extends ConsumerStatefulWidget {
  const CropScreen({super.key, required this.draft, this.confirmLabel = 'Leer datos'});

  final DraftReceipt draft;
  final String confirmLabel;

  @override
  ConsumerState<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends ConsumerState<CropScreen> {
  late DraftReceipt _draft = widget.draft;
  late Quad _quad = widget.draft.quad ?? Quad.full;
  Size? _imageSize;
  int _version = 0;
  bool _busy = false;
  int? _dragging;

  String get _path => _draft.workingPath!;

  @override
  void initState() {
    super.initState();
    _loadSize();
  }

  void _loadSize() {
    final provider = VfsImage(_path, version: _version);
    final stream = provider.resolve(ImageConfiguration.empty);
    late ImageStreamListener l;
    l = ImageStreamListener(
      (info, _) {
        if (mounted) {
          setState(() => _imageSize = Size(info.image.width.toDouble(), info.image.height.toDouble()));
        }
        stream.removeListener(l);
      },
      onError: (e, _) {
        stream.removeListener(l);
        if (mounted) showSnack(context, 'No se pudo abrir la imagen.', error: true);
      },
    );
    stream.addListener(l);
  }

  Future<void> _rotate(int turns) async {
    setState(() => _busy = true);
    try {
      final updated = await ref.read(scanPipelineProvider).rotate(_draft, turns);
      await VfsImage(_path, version: _version).evict();
      setState(() {
        _draft = updated;
        _quad = updated.quad ?? Quad.full;
        _version++;
        _imageSize = null;
      });
      _loadSize();
    } catch (e) {
      if (mounted) showSnack(context, 'No se pudo rotar: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final settings = ref.read(settingsProvider);
    final pipeline = ref.read(scanPipelineProvider);
    try {
      final processed = await runWithProgress(
        context,
        'Mejorando la imagen y leyendo el comprobante…',
        () => pipeline.process(_draft, settings, quad: _quad),
      );
      if (mounted) Navigator.pop(context, processed);
    } catch (e) {
      if (mounted) showSnack(context, 'No se pudo procesar la imagen: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recortar y enderezar'),
        actions: [
          IconButton(
            tooltip: 'Rotar a la izquierda',
            onPressed: _busy ? null : () => _rotate(3),
            icon: const Icon(Icons.rotate_left),
          ),
          IconButton(
            tooltip: 'Rotar a la derecha',
            onPressed: _busy ? null : () => _rotate(1),
            icon: const Icon(Icons.rotate_right),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _imageSize == null
                  ? const Center(child: CircularProgressIndicator())
                  : LayoutBuilder(
                      builder: (context, c) {
                        final rect = _fitRect(_imageSize!, Size(c.maxWidth, c.maxHeight), 24);
                        return Stack(
                          children: [
                            Positioned.fromRect(
                              rect: rect,
                              child: Image(
                                image: VfsImage(_path, version: _version),
                                key: ValueKey(_version),
                                fit: BoxFit.fill,
                                gaplessPlayback: true,
                              ),
                            ),
                            Positioned.fill(
                              child: IgnorePointer(
                                child: CustomPaint(painter: _QuadPainter(_quad, rect, t.colorScheme.primary)),
                              ),
                            ),
                            for (var i = 0; i < 4; i++) _handle(i, rect, t),
                            if (_busy) const Center(child: CircularProgressIndicator()),
                          ],
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                'Arrastrá las esquinas hasta los bordes del comprobante.',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy || _draft.quad == null ? null : () => setState(() => _quad = _draft.quad!),
                    icon: const Icon(Icons.auto_fix_high),
                    label: const Text('Automático'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => setState(() => _quad = Quad.full),
                    icon: const Icon(Icons.fullscreen),
                    label: const Text('Imagen completa'),
                  ),
                  FilledButton.icon(
                    onPressed: _busy || !_quad.isConvex ? null : _confirm,
                    icon: const Icon(Icons.check),
                    label: Text(widget.confirmLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _handle(int i, Rect rect, ThemeData t) {
    const size = 44.0;
    final pos = Offset(rect.left + _quad.x(i) * rect.width, rect.top + _quad.y(i) * rect.height);
    return Positioned(
      left: pos.dx - size / 2,
      top: pos.dy - size / 2,
      width: size,
      height: size,
      child: Semantics(
        label: const [
          'Esquina superior izquierda',
          'Esquina superior derecha',
          'Esquina inferior derecha',
          'Esquina inferior izquierda',
        ][i],
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) => setState(() => _dragging = i),
          onPanEnd: (_) => setState(() => _dragging = null),
          onPanUpdate: (d) {
            setState(() {
              _quad = _quad.copyWithPoint(
                i,
                _quad.x(i) + d.delta.dx / rect.width,
                _quad.y(i) + d.delta.dy / rect.height,
              );
            });
          },
          child: Center(
            child: Container(
              width: _dragging == i ? 30 : 22,
              height: _dragging == i ? 30 : 22,
              decoration: BoxDecoration(
                color: t.colorScheme.primary.withValues(alpha: 0.35),
                shape: BoxShape.circle,
                border: Border.all(color: t.colorScheme.primary, width: 3),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static Rect _fitRect(Size image, Size box, double margin) {
    final avail = Size(box.width - margin * 2, box.height - margin * 2);
    final s = (avail.width / image.width).clamp(0.0, avail.height / image.height);
    final w = image.width * s, h = image.height * s;
    return Rect.fromLTWH((box.width - w) / 2, (box.height - h) / 2, w, h);
  }
}

class _QuadPainter extends CustomPainter {
  _QuadPainter(this.quad, this.rect, this.color);
  final Quad quad;
  final Rect rect;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    Offset pt(int i) => Offset(rect.left + quad.x(i) * rect.width, rect.top + quad.y(i) * rect.height);
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < 4; i++) {
      path.lineTo(pt(i).dx, pt(i).dy);
    }
    path.close();
    final outside = Path.combine(PathOperation.difference, Path()..addRect(rect), path);
    canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: 0.45));
    canvas.drawPath(
      path,
      Paint()
        ..color = quad.isConvex ? color : Colors.red
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(covariant _QuadPainter old) => old.quad != quad || old.rect != rect || old.color != color;
}
