import 'receipt_field.dart';

/// Resultado del análisis OCR de un comprobante. Cada campo detectado tiene una
/// confianza entre 0 y 1. Un campo ausente no tiene confianza.
class ParsedReceipt {
  const ParsedReceipt({
    this.date,
    this.time,
    this.merchant,
    this.amountCents,
    this.currency,
    this.cuit,
    this.receiptNumber,
    this.receiptType,
    this.vatCents,
    this.paymentMethod,
    this.category,
    this.confidence = const {},
    this.rawText = '',
  });

  final DateTime? date;
  final String? time;
  final String? merchant;
  final int? amountCents;
  final String? currency;
  final String? cuit;
  final String? receiptNumber;
  final String? receiptType;
  final int? vatCents;
  final String? paymentMethod;
  final String? category;
  final Map<ReceiptField, double> confidence;
  final String rawText;

  /// Copia con otro mapa de confianza.
  ParsedReceipt withConfidence(Map<ReceiptField, double> c) => ParsedReceipt(
    date: date,
    time: time,
    merchant: merchant,
    amountCents: amountCents,
    currency: currency,
    cuit: cuit,
    receiptNumber: receiptNumber,
    receiptType: receiptType,
    vatCents: vatCents,
    paymentMethod: paymentMethod,
    category: category,
    confidence: c,
    rawText: rawText,
  );

  /// Cantidad de campos encontrados (sirve para comparar orientaciones).
  int get foundCount => confidence.length;

  /// Puntaje de calidad del reconocimiento.
  double get quality => confidence.values.fold(0.0, (a, b) => a + b);
}
