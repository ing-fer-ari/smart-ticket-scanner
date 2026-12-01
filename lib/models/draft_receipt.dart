import '../services/image_processing/document_detector.dart';
import 'parsed_receipt.dart';
import 'receipt.dart';
import 'receipt_field.dart';

enum DraftStatus { preparing, processing, ready, error, saved }

/// Comprobante escaneado que todavía no se guardó (registro provisional).
class DraftReceipt {
  const DraftReceipt({
    required this.id,
    required this.originalPath,
    this.workingPath,
    this.processedPath,
    this.quad,
    this.parsed,
    this.receipt,
    this.status = DraftStatus.preparing,
    this.error,
    this.reviewed = false,
  });

  /// Id del futuro comprobante.
  final String id;

  /// Copia exacta de la foto tomada/importada.
  final String originalPath;

  /// Imagen orientada y reducida, sobre la que se ajusta el recorte.
  final String? workingPath;

  /// Imagen recortada y mejorada que se pasa al OCR.
  final String? processedPath;
  final Quad? quad;
  final ParsedReceipt? parsed;

  /// Valores actuales (detectados y/o corregidos por el usuario).
  final Receipt? receipt;
  final DraftStatus status;
  final String? error;

  /// El usuario abrió y confirmó la revisión.
  final bool reviewed;

  Map<ReceiptField, double> get confidence => parsed?.confidence ?? const {};

  bool get isSaved => status == DraftStatus.saved;
  bool get isBusy => status == DraftStatus.preparing || status == DraftStatus.processing;

  /// Campos esenciales o con baja confianza. Un borrador con dudas no se guarda automáticamente.
  List<ReceiptField> doubtfulFields(double threshold) {
    final r = receipt;
    if (r == null) return const [ReceiptField.amount, ReceiptField.date];
    final result = <ReceiptField>[];
    if (r.amountCents == null) result.add(ReceiptField.amount);
    if (r.date == null) result.add(ReceiptField.date);
    if (r.merchant.trim().isEmpty) result.add(ReceiptField.merchant);
    if (r.paymentMethod == null) result.add(ReceiptField.paymentMethod);
    confidence.forEach((f, c) {
      if (c < threshold && !result.contains(f)) result.add(f);
    });
    return result;
  }

  bool hasDoubts(double threshold) => !reviewed && doubtfulFields(threshold).isNotEmpty;

  static const _unset = Object();

  DraftReceipt copyWith({
    Object? workingPath = _unset,
    Object? processedPath = _unset,
    Object? quad = _unset,
    Object? parsed = _unset,
    Object? receipt = _unset,
    DraftStatus? status,
    Object? error = _unset,
    bool? reviewed,
  }) => DraftReceipt(
    id: id,
    originalPath: originalPath,
    workingPath: identical(workingPath, _unset) ? this.workingPath : workingPath as String?,
    processedPath: identical(processedPath, _unset) ? this.processedPath : processedPath as String?,
    quad: identical(quad, _unset) ? this.quad : quad as Quad?,
    parsed: identical(parsed, _unset) ? this.parsed : parsed as ParsedReceipt?,
    receipt: identical(receipt, _unset) ? this.receipt : receipt as Receipt?,
    status: status ?? this.status,
    error: identical(error, _unset) ? this.error : error as String?,
    reviewed: reviewed ?? this.reviewed,
  );
}
