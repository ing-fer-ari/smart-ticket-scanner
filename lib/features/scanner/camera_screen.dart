import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../services/camera/permission_service.dart';

/// Cámara para comprobantes.
///
/// * Modo simple: devuelve la ruta de la foto con `Navigator.pop`.
/// * Modo lote: llama a [onCapture] por cada foto y sigue abierta hasta "Listo".
class CameraScreen extends ConsumerStatefulWidget {
  const CameraScreen({super.key, this.batch = false, this.onCapture, this.batchCount});

  final bool batch;
  final void Function(XFile file)? onCapture;

  /// Cantidad de fotos ya capturadas en el lote (para mostrar el contador).
  final ValueListenable<int>? batchCount;

  @override
  ConsumerState<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends ConsumerState<CameraScreen> with WidgetsBindingObserver {
  CameraController? _controller;
  List<CameraDescription> _cameras = const [];
  CameraAccess? _access;
  String? _error;
  bool _capturing = false;
  FlashMode _flash = FlashMode.off;
  bool _flashFeedback = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      if (c != null && c.value.isInitialized) {
        _controller = null;
        c.dispose();
        if (mounted) setState(() {});
      }
    } else if (state == AppLifecycleState.resumed && _controller == null) {
      _init();
    }
  }

  Future<void> _init() async {
    final access = await ref.read(permissionServiceProvider).requestCamera();
    if (!mounted) return;
    setState(() {
      _access = access;
      _error = null;
    });
    if (access != CameraAccess.granted) return;
    try {
      _cameras = _cameras.isEmpty ? await availableCameras() : _cameras;
      if (_cameras.isEmpty) {
        setState(() => _error = 'No se encontró ninguna cámara en el dispositivo.');
        return;
      }
      final back = _cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => _cameras.first,
      );
      final controller = CameraController(
        back,
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      try {
        await controller.setFlashMode(_flash);
        await controller.setFocusMode(FocusMode.auto);
      } catch (_) {}
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.code.contains('AccessDenied') || e.code.contains('Restricted')) {
          _access = CameraAccess.permanentlyDenied;
        } else {
          _error = 'No se pudo abrir la cámara (${e.description ?? e.code}).';
        }
      });
    }
  }

  Future<void> _capture() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _capturing || c.value.isTakingPicture) return;
    setState(() => _capturing = true);
    try {
      HapticFeedback.mediumImpact();
      final file = await c.takePicture();
      if (!mounted) return;
      if (widget.batch) {
        widget.onCapture?.call(file);
        setState(() => _flashFeedback = true);
        Future.delayed(const Duration(milliseconds: 150), () {
          if (mounted) setState(() => _flashFeedback = false);
        });
      } else {
        Navigator.pop(context, file);
      }
    } on CameraException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se pudo tomar la foto: ${e.description ?? e.code}')));
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _toggleFlash() async {
    final next = switch (_flash) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.torch,
      _ => FlashMode.off,
    };
    try {
      await _controller?.setFlashMode(next);
      setState(() => _flash = next);
    } catch (_) {}
  }

  IconData get _flashIcon => switch (_flash) {
    FlashMode.off => Icons.flash_off,
    FlashMode.auto => Icons.flash_auto,
    _ => Icons.flashlight_on,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.batch ? 'Escaneo múltiple' : 'Escanear ticket'),
        actions: [
          if (_controller != null) IconButton(tooltip: 'Flash', onPressed: _toggleFlash, icon: Icon(_flashIcon)),
        ],
      ),
      body: SafeArea(child: _body()),
    );
  }

  Widget _body() {
    if (_access == CameraAccess.permanentlyDenied ||
        _access == CameraAccess.restricted ||
        _access == CameraAccess.denied) {
      return _PermissionMessage(
        permanentlyDenied: _access != CameraAccess.denied,
        onRetry: _init,
        onOpenSettings: () => ref.read(permissionServiceProvider).openSystemSettings(),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error!,
            style: const TextStyle(color: Colors.white),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // CameraPreview ya ajusta la relación de aspecto según la orientación.
              Center(child: CameraPreview(c)),
              IgnorePointer(child: CustomPaint(painter: _GuidePainter())),
              if (_flashFeedback) Container(color: Colors.white.withValues(alpha: 0.6)),
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: Text(
                  'Encuadrá el comprobante completo sobre un fondo oscuro y con buena luz.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
          child: Row(
            children: [
              Expanded(
                child: widget.batch && widget.batchCount != null
                    ? ValueListenableBuilder<int>(
                        valueListenable: widget.batchCount!,
                        builder: (_, n, _) => Text(
                          '$n ${n == 1 ? 'foto' : 'fotos'}',
                          style: const TextStyle(color: Colors.white, fontSize: 16),
                        ),
                      )
                    : const SizedBox(),
              ),
              Semantics(
                button: true,
                label: 'Tomar foto',
                child: GestureDetector(
                  onTap: _capture,
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 4),
                    ),
                    padding: const EdgeInsets.all(5),
                    child: Container(
                      decoration: BoxDecoration(shape: BoxShape.circle, color: _capturing ? Colors.grey : Colors.white),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: widget.batch
                      ? FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Listo'))
                      : const SizedBox(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PermissionMessage extends StatelessWidget {
  const _PermissionMessage({required this.permanentlyDenied, required this.onRetry, required this.onOpenSettings});
  final bool permanentlyDenied;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography_outlined, color: Colors.white, size: 56),
            const SizedBox(height: 16),
            const Text(
              'Se necesita permiso para usar la cámara',
              style: TextStyle(color: Colors.white, fontSize: 18),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              permanentlyDenied
                  ? 'El permiso fue denegado. Podés habilitarlo desde los ajustes del sistema.'
                  : 'La cámara se usa sólo para fotografiar comprobantes. Las fotos no salen del dispositivo.',
              style: const TextStyle(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            if (permanentlyDenied)
              FilledButton.icon(
                onPressed: onOpenSettings,
                icon: const Icon(Icons.settings),
                label: const Text('Abrir ajustes'),
              )
            else
              FilledButton(onPressed: onRetry, child: const Text('Permitir cámara')),
            if (permanentlyDenied) TextButton(onPressed: onRetry, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }
}

/// Marco guía con esquinas.
class _GuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * 0.82;
    final h = size.height * 0.82;
    final r = Rect.fromCenter(center: size.center(Offset.zero), width: w, height: h);
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    const l = 28.0;
    for (final (o, dx, dy) in [
      (r.topLeft, 1.0, 1.0),
      (r.topRight, -1.0, 1.0),
      (r.bottomLeft, 1.0, -1.0),
      (r.bottomRight, -1.0, -1.0),
    ]) {
      canvas.drawLine(o, o + Offset(l * dx, 0), p);
      canvas.drawLine(o, o + Offset(0, l * dy), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
