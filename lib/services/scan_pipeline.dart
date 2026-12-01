import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../models/app_settings.dart';
import '../models/draft_receipt.dart';
import '../models/parsed_receipt.dart';
import '../models/receipt.dart';
import '../models/receipt_field.dart';
import 'image_processing/document_detector.dart';
import 'image_processing/image_processor.dart';
import 'ocr/ocr_models.dart';
import 'ocr/receipt_parser.dart';
import 'ocr/text_recognizer.dart';
import 'storage/image_storage.dart';

/// Orquesta el flujo completo: foto → imagen preparada → recorte/mejora → OCR → análisis.
class ScanPipeline {
  ScanPipeline({required this.storage, required this.recognizer});

  final ImageStorage storage;
  final TextRecognizerService recognizer;
  static const _uuid = Uuid();

  /// Guarda la foto original (de la cámara o la galería) y genera la imagen de trabajo
  /// con las esquinas sugeridas.
  Future<DraftReceipt> prepare(XFile source) async {
    final id = _uuid.v4();
    final ext = p.extension(source.name).toLowerCase();
    final original = await storage.saveDraft(
      await source.readAsBytes(),
      'orig',
      ext: const ['.jpg', '.jpeg', '.png', '.webp', '.heic'].contains(ext) ? ext : '.jpg',
    );
    final working = storage.newDraftPath('work');
    final prepared = await ImageProcessor.prepare(original, working);
    return DraftReceipt(
      id: id,
      originalPath: original,
      workingPath: working,
      quad: prepared.suggestedQuad,
      status: DraftStatus.processing,
    );
  }

  /// Rota la imagen de trabajo y vuelve a detectar bordes.
  Future<DraftReceipt> rotate(DraftReceipt d, int quarterTurns) async {
    final prepared = await ImageProcessor.rotateFile(d.workingPath!, quarterTurns);
    return d.copyWith(quad: prepared.suggestedQuad);
  }

  /// Recorta, mejora, reconoce y analiza. [quad] sobrescribe las esquinas sugeridas.
  Future<DraftReceipt> process(DraftReceipt d, AppSettings settings, {Quad? quad}) async {
    final q = quad ?? d.quad;
    await storage.deletePath(d.processedPath);
    final processed = storage.newDraftPath('proc');
    final (w, h) = await ImageProcessor.enhance(d.workingPath!, processed, quad: q);

    var ocr = await recognizer.recognize(processed, width: w, height: h);
    var parsed = _parse(ocr);

    // Rotación automática según el ángulo dominante de las líneas de texto.
    final angle = OcrRows.dominantAngle(ocr.lines);
    if (angle != null && angle.abs() > 45) {
      final turns = (angle / 90).round();
      final degrees = ((-turns * 90) % 360 + 360) % 360;
      if (degrees != 0) {
        await ImageProcessor.rotateInPlace(processed, degrees);
        final rotated = await recognizer.recognize(processed, width: w, height: h);
        final rp = _parse(rotated);
        if (rp.quality >= parsed.quality) {
          ocr = rotated;
          parsed = rp;
        } else {
          await ImageProcessor.rotateInPlace(processed, 360 - degrees);
        }
      }
    }
    // Último recurso: si casi no se reconoció nada, probar la imagen invertida.
    if (parsed.amountCents == null && parsed.foundCount < 2) {
      await ImageProcessor.rotateInPlace(processed, 180);
      final flipped = await recognizer.recognize(processed, width: w, height: h);
      final fp = _parse(flipped);
      if (fp.quality > parsed.quality) {
        ocr = flipped;
        parsed = fp;
      } else {
        await ImageProcessor.rotateInPlace(processed, 180);
      }
    }

    // Método de pago: se propone el último que eligió el usuario (TC CORPO, Efectivo…);
    // si nunca eligió uno, el que se leyó en el ticket.
    final last = _matchOption(settings.lastPaymentMethod, settings.paymentMethods);
    if (last != null) {
      parsed = parsed.withConfidence({...parsed.confidence}..remove(ReceiptField.paymentMethod));
    }
    final payment = last ?? _matchOption(parsed.paymentMethod, settings.paymentMethods);

    final now = DateTime.now();
    final receipt = (d.receipt ?? Receipt(id: d.id, createdAt: now, updatedAt: now)).copyWith(
      date: parsed.date,
      time: parsed.time,
      merchant: parsed.merchant ?? '',
      amountCents: parsed.amountCents,
      currency: parsed.currency ?? settings.defaultCurrency,
      category: _matchOption(parsed.category, settings.categories),
      paymentMethod: payment,
      cuit: parsed.cuit,
      receiptNumber: parsed.receiptNumber,
      receiptType: parsed.receiptType,
      vatCents: parsed.vatCents,
      rawText: parsed.rawText,
    );
    return d.copyWith(
      processedPath: processed,
      quad: q,
      parsed: parsed,
      receipt: receipt,
      status: DraftStatus.ready,
      error: null,
    );
  }

  ParsedReceipt _parse(OcrResult ocr) => ReceiptParser().parse(OcrRows.group(ocr.lines));

  /// Ajusta el valor detectado a una opción configurada por el usuario (sin distinguir mayúsculas).
  static String? _matchOption(String? value, List<String> options) {
    if (value == null) return null;
    for (final o in options) {
      if (o.toLowerCase() == value.toLowerCase()) return o;
    }
    return null;
  }

  /// Borra los archivos temporales de un borrador descartado.
  Future<void> discard(DraftReceipt d) async {
    await storage.deletePath(d.originalPath);
    await storage.deletePath(d.workingPath);
    await storage.deletePath(d.processedPath);
  }
}
