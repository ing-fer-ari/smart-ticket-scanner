import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../models/draft_receipt.dart';
import '../../navigation/app_router.dart';
import '../../widgets/common.dart';
import '../batch_scanner/batch_controller.dart';
import 'camera_screen.dart';
import 'crop_screen.dart';
import 'review_screen.dart';

/// Flujos de escaneo iniciados desde la pantalla principal.
class ScanFlow {
  /// Cámara → recorte → OCR → revisión.
  static Future<void> scanWithCamera(BuildContext context, WidgetRef ref) async {
    if (kIsWeb) {
      // En el navegador se usa la cámara del sistema (Safari: "Tomar foto").
      await _pickAndProcess(context, ref, ImageSource.camera);
      return;
    }
    final file = await Navigator.push<XFile>(context, MaterialPageRoute(builder: (_) => const CameraScreen()));
    if (file == null || !context.mounted) return;
    await _processSingle(context, ref, file);
  }

  /// Galería (selector nativo, sin permisos de almacenamiento) → recorte → OCR → revisión.
  static Future<void> importFromGallery(BuildContext context, WidgetRef ref) =>
      _pickAndProcess(context, ref, ImageSource.gallery);

  static Future<void> _pickAndProcess(BuildContext context, WidgetRef ref, ImageSource source) async {
    try {
      final file = await _pick(source);
      if (file == null || !context.mounted) return;
      await _processSingle(context, ref, file);
    } catch (e) {
      if (context.mounted) showSnack(context, 'No se pudo abrir la imagen: $e', error: true);
    }
  }

  /// Selector nativo de imágenes. En el navegador la foto ya llega reducida a 2000 px,
  /// así el procesamiento es más rápido en el teléfono.
  static Future<XFile?> _pick(ImageSource source) => ImagePicker().pickImage(
    source: source,
    requestFullMetadata: false,
    maxWidth: kIsWeb ? 2000 : null,
    maxHeight: kIsWeb ? 2000 : null,
    imageQuality: kIsWeb ? 95 : null,
  );

  static Future<void> _processSingle(BuildContext context, WidgetRef ref, XFile file) async {
    final pipeline = ref.read(scanPipelineProvider);
    DraftReceipt draft;
    try {
      draft = await runWithProgress(context, 'Preparando imagen…', () => pipeline.prepare(file));
    } catch (e) {
      if (context.mounted) showSnack(context, 'No se pudo leer la imagen: $e', error: true);
      return;
    }
    if (!context.mounted) return;
    final processed = await Navigator.push<DraftReceipt>(
      context,
      MaterialPageRoute(builder: (_) => CropScreen(draft: draft)),
    );
    if (processed == null) {
      await pipeline.discard(draft);
      return;
    }
    if (!context.mounted) return;
    final result = await Navigator.push<ReviewResult>(
      context,
      MaterialPageRoute(builder: (_) => ReviewScreen.draft(draft: processed)),
    );
    if (result?.saved != null && context.mounted) {
      showSnack(context, 'Comprobante guardado.');
    }
  }

  /// Escaneo por lotes: la cámara queda abierta y cada foto se procesa en segundo plano.
  static Future<void> startBatch(BuildContext context, WidgetRef ref, {bool openBatchScreen = true}) async {
    final controller = ref.read(batchProvider.notifier);
    if (kIsWeb) {
      await _webBatch(context, ref, controller, openBatchScreen: openBatchScreen);
      return;
    }
    final count = ValueNotifier<int>(0);
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => CameraScreen(
          batch: true,
          batchCount: count,
          onCapture: (file) {
            count.value++;
            controller.addCapture(file);
          },
        ),
      ),
    );
    final captured = count.value;
    count.dispose();
    if (!context.mounted || !openBatchScreen) return;
    if (captured > 0 || ref.read(batchProvider).isNotEmpty) {
      await AppRouter.batch(context);
    }
  }

  /// Escaneo por lotes en el navegador: varias fotos de la fototeca de una vez, o fotos
  /// sucesivas con la cámara del sistema. Cada una se procesa en segundo plano.
  static Future<void> _webBatch(
    BuildContext context,
    WidgetRef ref,
    BatchController controller, {
    required bool openBatchScreen,
  }) async {
    var captured = 0;
    while (true) {
      if (!context.mounted) return;
      final choice = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (captured > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text('$captured ${captured == 1 ? 'foto agregada' : 'fotos agregadas'} al lote'),
                ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text(captured == 0 ? 'Sacar foto' : 'Sacar otra foto'),
                onTap: () => Navigator.pop(ctx, 'camera'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Elegir varias de la fototeca'),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.check),
                title: Text(captured == 0 ? 'Cancelar' : 'Listo, revisar el lote'),
                onTap: () => Navigator.pop(ctx, 'done'),
              ),
            ],
          ),
        ),
      );
      if (choice == null || choice == 'done') break;
      try {
        if (choice == 'camera') {
          final file = await _pick(ImageSource.camera);
          if (file == null) continue;
          controller.addCapture(file);
          captured++;
        } else {
          final files = await ImagePicker().pickMultiImage(
            requestFullMetadata: false,
            maxWidth: 2000,
            maxHeight: 2000,
            imageQuality: 95,
          );
          for (final f in files) {
            controller.addCapture(f);
          }
          captured += files.length;
        }
      } catch (e) {
        if (context.mounted) showSnack(context, 'No se pudo abrir la imagen: $e', error: true);
      }
    }
    if (!context.mounted || !openBatchScreen) return;
    if (captured > 0 || ref.read(batchProvider).isNotEmpty) {
      await AppRouter.batch(context);
    }
  }
}
