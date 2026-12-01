/// Campos estándar de un comprobante. La clave (`key`) se usa para persistir la
/// configuración de columnas; no debe cambiarse una vez publicada.
enum ReceiptField {
  date('date', 'Fecha'),
  time('time', 'Hora'),
  merchant('merchant', 'Comercio'),
  amount('amount', 'Importe'),
  currency('currency', 'Moneda'),
  category('category', 'Categoría'),
  paymentMethod('payment_method', 'Método de pago'),
  cuit('cuit', 'CUIT'),
  receiptNumber('receipt_number', 'Nº de comprobante'),
  receiptType('receipt_type', 'Tipo de comprobante'),
  vat('vat', 'IVA'),
  notes('notes', 'Observaciones'),
  createdAt('created_at', 'Fecha de creación'),
  id('id', 'Identificador'),
  imageFile('image_file', 'Archivo de imagen');

  const ReceiptField(this.key, this.label);

  final String key;
  final String label;

  static ReceiptField? fromKey(String key) {
    for (final f in values) {
      if (f.key == key) return f;
    }
    return null;
  }

  /// Campos que el OCR intenta detectar y que reciben un indicador de confianza.
  static const detectable = <ReceiptField>[
    date,
    time,
    merchant,
    amount,
    currency,
    cuit,
    receiptNumber,
    receiptType,
    vat,
    paymentMethod,
    category,
  ];
}
