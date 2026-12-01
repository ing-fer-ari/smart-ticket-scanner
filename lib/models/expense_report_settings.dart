import '../services/ocr/text_normalizer.dart';

/// Columna del informe de gastos donde se marca la "x" de cada comprobante.
///
/// "Acomodación" (columna D) no se marca: en la planilla es para las fechas de entrada/salida
/// del alojamiento y queda vacía.
enum ExpenseColumn {
  travel('viatico', 'Viático / Km'),
  meals('comida', 'Comida'),
  other('otro', 'Otro'),
  none('ninguna', 'Sin marcar');

  const ExpenseColumn(this.key, this.label);
  final String key;
  final String label;

  static ExpenseColumn? fromKey(String? k) {
    for (final v in values) {
      if (v.key == k) return v;
    }
    return null;
  }
}

/// Qué va en el CSV: el informe de gastos (planilla de viáticos) o la tabla por columnas.
enum CsvLayout {
  expenseReport('informe', 'Informe de gastos'),
  table('tabla', 'Tabla por columnas');

  const CsvLayout(this.key, this.label);
  final String key;
  final String label;

  static CsvLayout fromKey(String? k) => values.firstWhere((v) => v.key == k, orElse: () => CsvLayout.expenseReport);
}

/// Datos fijos del informe de gastos (planilla "viático y acomodación").
class ExpenseReportSettings {
  const ExpenseReportSettings({
    this.employeeName = '',
    this.position = '',
    this.cuil = '',
    this.department = '',
    this.supervisor = '',
    this.employeeNumber = '',
    this.returnNumber = '',
    this.filePrefix = '',
    this.categoryColumns = const {},
  });

  final String employeeName;
  final String position;
  final String cuil;
  final String department;
  final String supervisor;
  final String employeeNumber;

  /// "No. de devolución" del informe.
  final String returnNumber;

  /// Prefijo del nombre de archivo (por ejemplo las iniciales: AJF_JUN_2026_GASTOS.csv).
  final String filePrefix;

  /// Categoría → clave de [ExpenseColumn]. Lo que no está aquí se deduce del nombre.
  final Map<String, String> categoryColumns;

  bool get hasEmployeeData => employeeName.trim().isNotEmpty;

  ExpenseColumn columnFor(String? category) {
    if (category == null || category.trim().isEmpty) return ExpenseColumn.none;
    return ExpenseColumn.fromKey(categoryColumns[category]) ?? guessColumn(category);
  }

  /// Columna sugerida según el nombre de la categoría.
  static ExpenseColumn guessColumn(String category) {
    final c = TextNormalizer.upper(category);
    bool any(List<String> keys) => keys.any(c.contains);
    if (any(const [
      'COMBUST',
      'TRANSP',
      'VIAJ',
      'VUELO',
      'PASAJ',
      'PEAJ',
      'ESTACION',
      'COCHERA',
      'TAXI',
      'REMIS',
      'UBER',
      'NAFTA',
      'VIATIC',
      'KM',
    ])) {
      return ExpenseColumn.travel;
    }
    if (any(const ['GASTRON', 'COMID', 'RESTAUR', 'SUPERMERC', 'ALMUER', 'CENA', 'DESAYUN', 'CAFE', 'ALIMENT'])) {
      return ExpenseColumn.meals;
    }
    return ExpenseColumn.other;
  }

  ExpenseReportSettings copyWith({
    String? employeeName,
    String? position,
    String? cuil,
    String? department,
    String? supervisor,
    String? employeeNumber,
    String? returnNumber,
    String? filePrefix,
    Map<String, String>? categoryColumns,
  }) => ExpenseReportSettings(
    employeeName: employeeName ?? this.employeeName,
    position: position ?? this.position,
    cuil: cuil ?? this.cuil,
    department: department ?? this.department,
    supervisor: supervisor ?? this.supervisor,
    employeeNumber: employeeNumber ?? this.employeeNumber,
    returnNumber: returnNumber ?? this.returnNumber,
    filePrefix: filePrefix ?? this.filePrefix,
    categoryColumns: categoryColumns ?? this.categoryColumns,
  );

  Map<String, Object?> toJson() => {
    'employeeName': employeeName,
    'position': position,
    'cuil': cuil,
    'department': department,
    'supervisor': supervisor,
    'employeeNumber': employeeNumber,
    'returnNumber': returnNumber,
    'filePrefix': filePrefix,
    'categoryColumns': categoryColumns,
  };

  factory ExpenseReportSettings.fromJson(Map<String, Object?> j) {
    String s(String k) => (j[k] as String?) ?? '';
    final cols = j['categoryColumns'];
    return ExpenseReportSettings(
      employeeName: s('employeeName'),
      position: s('position'),
      cuil: s('cuil'),
      department: s('department'),
      supervisor: s('supervisor'),
      employeeNumber: s('employeeNumber'),
      returnNumber: s('returnNumber'),
      filePrefix: s('filePrefix'),
      categoryColumns: cols is Map
          ? {
              for (final e in cols.entries)
                if (ExpenseColumn.fromKey(e.value?.toString()) != null) e.key.toString(): e.value.toString(),
            }
          : const {},
    );
  }
}
