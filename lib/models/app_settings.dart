import 'expense_report_settings.dart';
import 'receipt_field.dart';

/// Tipo de dato de un campo personalizado.
enum CustomFieldType {
  text('text', 'Texto'),
  number('number', 'Número'),
  date('date', 'Fecha');

  const CustomFieldType(this.key, this.label);
  final String key;
  final String label;

  static CustomFieldType fromKey(String? k) => values.firstWhere((v) => v.key == k, orElse: () => CustomFieldType.text);
}

class CustomField {
  const CustomField({required this.id, required this.name, this.type = CustomFieldType.text});

  final String id;
  final String name;
  final CustomFieldType type;

  CustomField copyWith({String? name, CustomFieldType? type}) =>
      CustomField(id: id, name: name ?? this.name, type: type ?? this.type);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'type': type.key};

  factory CustomField.fromJson(Map<String, Object?> j) => CustomField(
    id: j['id'] as String,
    name: (j['name'] as String?) ?? '',
    type: CustomFieldType.fromKey(j['type'] as String?),
  );
}

/// Columna de la planilla de exportación.
///
/// `source` es `field:<clave>` para un campo estándar ([ReceiptField]) o
/// `custom:<id>` para un campo personalizado.
class SheetColumn {
  const SheetColumn({required this.id, required this.header, required this.source, this.enabled = true});

  final String id;
  final String header;
  final String source;
  final bool enabled;

  ReceiptField? get field => source.startsWith('field:') ? ReceiptField.fromKey(source.substring(6)) : null;
  String? get customFieldId => source.startsWith('custom:') ? source.substring(7) : null;

  SheetColumn copyWith({String? header, String? source, bool? enabled}) => SheetColumn(
    id: id,
    header: header ?? this.header,
    source: source ?? this.source,
    enabled: enabled ?? this.enabled,
  );

  Map<String, Object?> toJson() => {'id': id, 'header': header, 'source': source, 'enabled': enabled};

  factory SheetColumn.fromJson(Map<String, Object?> j) => SheetColumn(
    id: j['id'] as String,
    header: (j['header'] as String?) ?? '',
    source: j['source'] as String,
    enabled: (j['enabled'] as bool?) ?? true,
  );

  static SheetColumn forField(ReceiptField f, {bool enabled = true}) =>
      SheetColumn(id: 'col_${f.key}', header: f.label, source: 'field:${f.key}', enabled: enabled);
}

/// Formatos de fecha disponibles (patrones de `intl`).
const kDateFormats = <String>['dd/MM/yyyy', 'dd-MM-yyyy', 'dd/MM/yy', 'yyyy-MM-dd', 'MM/dd/yyyy'];

/// Formatos de hora disponibles.
const kTimeFormats = <String>['HH:mm', 'HH:mm:ss', 'hh:mm a'];

const kCurrencies = <String>['ARS', 'USD', 'EUR', 'BRL', 'UYU', 'CLP'];

const kDefaultCategories = <String>[
  'Supermercado',
  'Combustible',
  'Gastronomía',
  'Alojamiento',
  'Viajes',
  'Estacionamiento',
  'Peajes',
  'Farmacia y salud',
  'Transporte',
  'Servicios',
  'Hogar',
  'Indumentaria',
  'Tecnología',
  'Entretenimiento',
  'Educación',
  'Otros',
];

const kDefaultPaymentMethods = <String>[
  'Efectivo',
  'TC CORPO',
  'Tarjeta de débito',
  'Tarjeta de crédito',
  'Mercado Pago / QR',
  'Transferencia',
  'Cuenta corriente',
  'Otro',
];

const kReceiptTypes = <String>[
  'Factura A',
  'Factura B',
  'Factura C',
  'Factura M',
  'Tique',
  'Tique Factura A',
  'Tique Factura B',
  'Tique Factura C',
  'Nota de crédito A',
  'Nota de crédito B',
  'Nota de crédito C',
  'Nota de débito',
  'Recibo',
  'Ticket no fiscal',
  'Otro',
];

/// Configuración de la app (regional + planillas). Se persiste en SQLite.
class AppSettings {
  const AppSettings({
    required this.columns,
    this.customFields = const [],
    this.dateFormat = 'dd/MM/yyyy',
    this.timeFormat = 'HH:mm',
    this.decimalSeparator = ',',
    this.thousandsSeparator = '.',
    this.csvSeparator = ';',
    this.csvBom = true,
    this.includeMonthlySummary = true,
    this.categories = kDefaultCategories,
    this.paymentMethods = kDefaultPaymentMethods,
    this.defaultCurrency = 'ARS',
    this.confidenceThreshold = 0.7,
    this.csvLayout = CsvLayout.expenseReport,
    this.report = const ExpenseReportSettings(),
    this.lastPaymentMethod,
  });

  /// Versión del formato guardado (para migraciones).
  static const version = 2;

  /// Rubros y métodos de pago agregados en la versión 2: se suman a listas guardadas antes.
  static const _v2Categories = ['Alojamiento', 'Viajes', 'Estacionamiento', 'Peajes'];
  static const _v2PaymentMethods = ['TC CORPO'];

  final List<SheetColumn> columns;
  final List<CustomField> customFields;
  final String dateFormat;
  final String timeFormat;

  /// ',' o '.'.
  final String decimalSeparator;

  /// '.', ',', ' ' o '' (sin separador).
  final String thousandsSeparator;

  /// ';' o ','.
  final String csvSeparator;
  final bool csvBom;
  final bool includeMonthlySummary;
  final List<String> categories;
  final List<String> paymentMethods;
  final String defaultCurrency;

  /// Por debajo de esta confianza un campo se considera dudoso.
  final double confidenceThreshold;

  /// Formato del CSV: informe de gastos (planilla de viáticos) o tabla por columnas.
  final CsvLayout csvLayout;

  /// Datos del informe de gastos.
  final ExpenseReportSettings report;

  /// Último método de pago elegido al escanear: se propone en el siguiente comprobante.
  final String? lastPaymentMethod;

  static List<SheetColumn> defaultColumns() => [
    SheetColumn.forField(ReceiptField.date),
    SheetColumn.forField(ReceiptField.time),
    SheetColumn.forField(ReceiptField.merchant),
    SheetColumn.forField(ReceiptField.amount),
    SheetColumn.forField(ReceiptField.currency),
    SheetColumn.forField(ReceiptField.category),
    SheetColumn.forField(ReceiptField.paymentMethod),
    SheetColumn.forField(ReceiptField.cuit),
    SheetColumn.forField(ReceiptField.receiptNumber),
    SheetColumn.forField(ReceiptField.receiptType),
    SheetColumn.forField(ReceiptField.vat),
    SheetColumn.forField(ReceiptField.notes),
    SheetColumn.forField(ReceiptField.createdAt, enabled: false),
    SheetColumn.forField(ReceiptField.id, enabled: false),
    SheetColumn.forField(ReceiptField.imageFile, enabled: false),
  ];

  factory AppSettings.defaults() => AppSettings(columns: defaultColumns());

  CustomField? customFieldById(String id) {
    for (final f in customFields) {
      if (f.id == id) return f;
    }
    return null;
  }

  AppSettings copyWith({
    List<SheetColumn>? columns,
    List<CustomField>? customFields,
    String? dateFormat,
    String? timeFormat,
    String? decimalSeparator,
    String? thousandsSeparator,
    String? csvSeparator,
    bool? csvBom,
    bool? includeMonthlySummary,
    List<String>? categories,
    List<String>? paymentMethods,
    String? defaultCurrency,
    double? confidenceThreshold,
    CsvLayout? csvLayout,
    ExpenseReportSettings? report,
    String? lastPaymentMethod,
  }) => AppSettings(
    columns: columns ?? this.columns,
    customFields: customFields ?? this.customFields,
    dateFormat: dateFormat ?? this.dateFormat,
    timeFormat: timeFormat ?? this.timeFormat,
    decimalSeparator: decimalSeparator ?? this.decimalSeparator,
    thousandsSeparator: thousandsSeparator ?? this.thousandsSeparator,
    csvSeparator: csvSeparator ?? this.csvSeparator,
    csvBom: csvBom ?? this.csvBom,
    includeMonthlySummary: includeMonthlySummary ?? this.includeMonthlySummary,
    categories: categories ?? this.categories,
    paymentMethods: paymentMethods ?? this.paymentMethods,
    defaultCurrency: defaultCurrency ?? this.defaultCurrency,
    confidenceThreshold: confidenceThreshold ?? this.confidenceThreshold,
    csvLayout: csvLayout ?? this.csvLayout,
    report: report ?? this.report,
    lastPaymentMethod: lastPaymentMethod ?? this.lastPaymentMethod,
  );

  Map<String, Object?> toJson() => {
    'version': version,
    'columns': columns.map((c) => c.toJson()).toList(),
    'customFields': customFields.map((c) => c.toJson()).toList(),
    'dateFormat': dateFormat,
    'timeFormat': timeFormat,
    'decimalSeparator': decimalSeparator,
    'thousandsSeparator': thousandsSeparator,
    'csvSeparator': csvSeparator,
    'csvBom': csvBom,
    'includeMonthlySummary': includeMonthlySummary,
    'categories': categories,
    'paymentMethods': paymentMethods,
    'defaultCurrency': defaultCurrency,
    'confidenceThreshold': confidenceThreshold,
    'csvLayout': csvLayout.key,
    'report': report.toJson(),
    'lastPaymentMethod': lastPaymentMethod,
  };

  factory AppSettings.fromJson(Map<String, Object?> j) {
    final d = AppSettings.defaults();
    List<T> list<T>(String key, T Function(Map<String, Object?>) f, List<T> fallback) {
      final v = j[key];
      if (v is! List) return fallback;
      return v.whereType<Map>().map((e) => f(e.cast<String, Object?>())).toList();
    }

    List<String> strings(String key, List<String> fallback) {
      final v = j[key];
      if (v is! List) return fallback;
      return v.map((e) => e.toString()).toList();
    }

    String str(String key, String fallback, [List<String>? allowed]) {
      final v = j[key];
      if (v is! String) return fallback;
      if (allowed != null && !allowed.contains(v)) return fallback;
      return v;
    }

    final saved = (j['version'] as num?)?.toInt() ?? 1;
    List<String> migrated(List<String> list, List<String> added) => saved >= 2
        ? list
        : [
            ...list,
            for (final a in added)
              if (!list.contains(a)) a,
          ];

    return AppSettings(
      columns: list('columns', SheetColumn.fromJson, d.columns),
      customFields: list('customFields', CustomField.fromJson, const []),
      dateFormat: str('dateFormat', d.dateFormat, kDateFormats),
      timeFormat: str('timeFormat', d.timeFormat, kTimeFormats),
      decimalSeparator: str('decimalSeparator', d.decimalSeparator, const [',', '.']),
      thousandsSeparator: str('thousandsSeparator', d.thousandsSeparator, const ['.', ',', ' ', '']),
      csvSeparator: str('csvSeparator', d.csvSeparator, const [';', ',', '\t']),
      csvBom: (j['csvBom'] as bool?) ?? d.csvBom,
      includeMonthlySummary: (j['includeMonthlySummary'] as bool?) ?? d.includeMonthlySummary,
      categories: migrated(strings('categories', d.categories), _v2Categories),
      paymentMethods: migrated(strings('paymentMethods', d.paymentMethods), _v2PaymentMethods),
      defaultCurrency: str('defaultCurrency', d.defaultCurrency),
      confidenceThreshold: (j['confidenceThreshold'] as num?)?.toDouble() ?? d.confidenceThreshold,
      csvLayout: CsvLayout.fromKey(j['csvLayout'] as String?),
      report: j['report'] is Map
          ? ExpenseReportSettings.fromJson((j['report'] as Map).cast<String, Object?>())
          : const ExpenseReportSettings(),
      lastPaymentMethod: j['lastPaymentMethod'] as String?,
    );
  }
}
