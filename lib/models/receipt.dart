import 'dart:convert';

const _unset = Object();

/// Comprobante guardado en la base de datos.
///
/// Los importes se guardan en centavos (enteros) para evitar errores de redondeo.
/// Las imágenes se guardan como nombres de archivo relativos a la carpeta de
/// imágenes de la app (en iOS la ruta absoluta del contenedor cambia entre
/// instalaciones/actualizaciones).
class Receipt {
  const Receipt({
    required this.id,
    this.date,
    this.time,
    this.merchant = '',
    this.amountCents,
    this.currency = 'ARS',
    this.category,
    this.paymentMethod,
    this.cuit,
    this.receiptNumber,
    this.receiptType,
    this.vatCents,
    this.notes,
    this.imageFile,
    this.processedImageFile,
    this.rawText,
    this.customValues = const {},
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;

  /// Solo la fecha (la hora se ignora).
  final DateTime? date;

  /// Hora normalizada `HH:mm:ss`.
  final String? time;
  final String merchant;
  final int? amountCents;
  final String currency;
  final String? category;
  final String? paymentMethod;
  final String? cuit;
  final String? receiptNumber;
  final String? receiptType;
  final int? vatCents;
  final String? notes;
  final String? imageFile;
  final String? processedImageFile;
  final String? rawText;

  /// Valores de campos personalizados: id del campo → valor en texto.
  final Map<String, String> customValues;
  final DateTime createdAt;
  final DateTime updatedAt;

  double? get amount => amountCents == null ? null : amountCents! / 100;
  double? get vat => vatCents == null ? null : vatCents! / 100;

  Receipt copyWith({
    Object? date = _unset,
    Object? time = _unset,
    String? merchant,
    Object? amountCents = _unset,
    String? currency,
    Object? category = _unset,
    Object? paymentMethod = _unset,
    Object? cuit = _unset,
    Object? receiptNumber = _unset,
    Object? receiptType = _unset,
    Object? vatCents = _unset,
    Object? notes = _unset,
    Object? imageFile = _unset,
    Object? processedImageFile = _unset,
    Object? rawText = _unset,
    Map<String, String>? customValues,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Receipt(
      id: id,
      date: identical(date, _unset) ? this.date : date as DateTime?,
      time: identical(time, _unset) ? this.time : time as String?,
      merchant: merchant ?? this.merchant,
      amountCents: identical(amountCents, _unset) ? this.amountCents : amountCents as int?,
      currency: currency ?? this.currency,
      category: identical(category, _unset) ? this.category : category as String?,
      paymentMethod: identical(paymentMethod, _unset) ? this.paymentMethod : paymentMethod as String?,
      cuit: identical(cuit, _unset) ? this.cuit : cuit as String?,
      receiptNumber: identical(receiptNumber, _unset) ? this.receiptNumber : receiptNumber as String?,
      receiptType: identical(receiptType, _unset) ? this.receiptType : receiptType as String?,
      vatCents: identical(vatCents, _unset) ? this.vatCents : vatCents as int?,
      notes: identical(notes, _unset) ? this.notes : notes as String?,
      imageFile: identical(imageFile, _unset) ? this.imageFile : imageFile as String?,
      processedImageFile: identical(processedImageFile, _unset)
          ? this.processedImageFile
          : processedImageFile as String?,
      rawText: identical(rawText, _unset) ? this.rawText : rawText as String?,
      customValues: customValues ?? this.customValues,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static String? _dateToDb(DateTime? d) => d == null
      ? null
      : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime? _dateFromDb(Object? v) {
    if (v is! String || v.isEmpty) return null;
    final p = v.split('-');
    if (p.length != 3) return null;
    return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'date': _dateToDb(date),
    'time': time,
    'merchant': merchant,
    'amount_cents': amountCents,
    'currency': currency,
    'category': category,
    'payment_method': paymentMethod,
    'cuit': cuit,
    'receipt_number': receiptNumber,
    'receipt_type': receiptType,
    'vat_cents': vatCents,
    'notes': notes,
    'image_file': imageFile,
    'processed_image_file': processedImageFile,
    'raw_text': rawText,
    'custom_values': jsonEncode(customValues),
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  factory Receipt.fromMap(Map<String, Object?> m) {
    Map<String, String> custom = const {};
    final cv = m['custom_values'];
    if (cv is String && cv.isNotEmpty) {
      final decoded = jsonDecode(cv);
      if (decoded is Map) {
        custom = decoded.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
      }
    }
    return Receipt(
      id: m['id'] as String,
      date: _dateFromDb(m['date']),
      time: m['time'] as String?,
      merchant: (m['merchant'] as String?) ?? '',
      amountCents: (m['amount_cents'] as num?)?.toInt(),
      currency: (m['currency'] as String?) ?? 'ARS',
      category: m['category'] as String?,
      paymentMethod: m['payment_method'] as String?,
      cuit: m['cuit'] as String?,
      receiptNumber: m['receipt_number'] as String?,
      receiptType: m['receipt_type'] as String?,
      vatCents: (m['vat_cents'] as num?)?.toInt(),
      notes: m['notes'] as String?,
      imageFile: m['image_file'] as String?,
      processedImageFile: m['processed_image_file'] as String?,
      rawText: m['raw_text'] as String?,
      customValues: custom,
      createdAt: DateTime.parse(m['created_at'] as String),
      updatedAt: DateTime.parse((m['updated_at'] as String?) ?? m['created_at'] as String),
    );
  }
}
