// Estilos de la planilla "viático y acomodación" de la empresa (celdas A1:L38), tomados del
// archivo original. Se usan igual para el Excel, la primera página del PDF y la vista previa.
part of 'report_template.dart';

const _fonts = <TFont>[
  TFont(10.0, 'Arial', color: 0xFF000000),
  TFont(10.0, 'Arial', color: 0xFF000000),
  TFont(10.0, 'Arial', color: 0xFF000000),
  TFont(10.0, 'Arial', color: 0xFF000000),
  TFont(10.0, 'Arial', color: 0xFF000000),
  TFont(9.0, 'Arial', color: 0xFF000000),
  TFont(12.0, 'Arial', color: 0xFF000000),
  TFont(10.0, 'Tahoma', color: 0xFF000000),
  TFont(8.0, 'Tahoma', color: 0xFF000000, italic: true),
  TFont(18.0, 'Tahoma', color: 0xFF333399),
  TFont(9.0, 'Tahoma', color: 0xFF808080, bold: true),
  TFont(10.0, 'Tahoma', color: 0xFF333333),
  TFont(8.0, 'Tahoma', color: 0xFF808080, bold: true),
  TFont(9.0, 'Tahoma', color: 0xFF333333),
  TFont(9.0, 'Tahoma', color: 0xFFFFFFFF, bold: true),
  TFont(10.0, 'Tahoma', color: 0xFFC0C0C0),
  TFont(8.0, 'Tahoma', color: 0xFF808080, bold: true, underline: true),
  TFont(9.0, 'Tahoma', color: 0xFF808080, bold: true, underline: true),
  TFont(10.0, 'Tahoma', color: 0xFF333333, bold: true),
];

/// Color de relleno sólido de cada relleno (null = sin relleno).
const _fills = <int?>[null, null, 0xFFFFFFFF, 0xFFFDF6E7, 0xFFEAEAEA, 0xFF333399, 0xFFFFFF00, 0xFFC0C0C0];

const _borders = <TBorder>[
  TBorder(null, null, null, null),
  TBorder(TSide('thin', 0xFF000000), TSide('thin', 0xFF000000), TSide('thin', 0xFF000000), TSide('thin', 0xFF000000)),
  TBorder(null, TSide('thin', 0xFF000000), null, null),
  TBorder(TSide('thin', 0xFF000000), null, TSide('thin', 0xFF000000), TSide('thin', 0xFF000000)),
  TBorder(TSide('thin', 0xFF000000), null, null, null),
  TBorder(null, null, null, TSide('thin', 0xFF000000)),
  TBorder(null, null, TSide('thin', 0xFF000000), TSide('thin', 0xFF000000)),
  TBorder(null, TSide('thin', 0xFF808080), TSide('thin', 0xFF808080), null),
  TBorder(TSide('thin', 0xFFD9D9D9), TSide('thin', 0xFFD9D9D9), TSide('thin', 0xFF808080), null),
  TBorder(TSide('thin', 0xFFD9D9D9), null, TSide('thin', 0xFF808080), null),
  TBorder(null, null, TSide('thin', 0xFF808080), null),
  TBorder(TSide('thin', 0xFF808080), null, TSide('thin', 0xFF808080), null),
  TBorder(null, null, TSide('hair', 0xFF808080), TSide('thin', 0xFF808080)),
  TBorder(TSide('hair', 0xFF808080), TSide('thin', 0xFF808080), null, TSide('hair', 0xFF808080)),
  TBorder(TSide('thin', 0xFF808080), TSide('thin', 0xFF808080), null, TSide('hair', 0xFF808080)),
  TBorder(TSide('thin', 0xFF808080), TSide('hair', 0xFF808080), TSide('thin', 0xFF808080), TSide('hair', 0xFF808080)),
  TBorder(TSide('thin', 0xFF808080), TSide('thin', 0xFF808080), null, null),
  TBorder(TSide('thin', 0xFF808080), TSide('thin', 0xFF808080), TSide('thin', 0xFFC0C0C0), TSide('thin', 0xFFC0C0C0)),
];

/// Formatos de celda de la planilla, con el número original del archivo de la empresa.
const _xfs = <int, TXf>{
  6: TXf(165, 5, 0, 1, HAlign.center, VAlign.center),
  7: TXf(165, 4, 0, 1, HAlign.center, VAlign.center, wrap: true),
  8: TXf(164, 4, 0, 0, HAlign.general, VAlign.center, wrap: true),
  9: TXf(164, 4, 0, 2, HAlign.left, VAlign.center, wrap: true),
  10: TXf(165, 6, 0, 3, HAlign.center, VAlign.center),
  11: TXf(165, 6, 0, 4, HAlign.center, VAlign.center),
  12: TXf(164, 7, 2, 0, HAlign.general, VAlign.center),
  13: TXf(164, 8, 3, 0, HAlign.center, VAlign.center),
  14: TXf(165, 5, 0, 0, HAlign.general, VAlign.bottom),
  15: TXf(164, 9, 0, 0, HAlign.left, VAlign.top),
  16: TXf(164, 10, 0, 0, HAlign.general, VAlign.bottom),
  17: TXf(164, 11, 0, 0, HAlign.left, VAlign.bottom),
  18: TXf(164, 11, 0, 0, HAlign.general, VAlign.bottom),
  19: TXf(164, 12, 0, 0, HAlign.center, VAlign.bottom, wrap: true),
  20: TXf(167, 11, 4, 5, HAlign.center, VAlign.bottom),
  21: TXf(168, 4, 0, 0, HAlign.left, VAlign.bottom),
  22: TXf(164, 11, 0, 5, HAlign.general, VAlign.bottom),
  23: TXf(164, 11, 4, 6, HAlign.center, VAlign.bottom),
  24: TXf(167, 11, 4, 6, HAlign.center, VAlign.bottom),
  25: TXf(164, 0, 0, 0, HAlign.general, VAlign.bottom),
  26: TXf(166, 0, 0, 0, HAlign.general, VAlign.bottom),
  27: TXf(164, 13, 0, 0, HAlign.general, VAlign.bottom),
  28: TXf(164, 11, 0, 0, HAlign.general, VAlign.bottom),
  29: TXf(164, 11, 4, 5, HAlign.center, VAlign.bottom),
  30: TXf(164, 13, 0, 0, HAlign.general, VAlign.bottom),
  31: TXf(164, 7, 0, 0, HAlign.general, VAlign.bottom),
  32: TXf(166, 7, 0, 0, HAlign.general, VAlign.bottom),
  33: TXf(169, 14, 5, 7, HAlign.center, VAlign.center),
  34: TXf(169, 14, 5, 8, HAlign.center, VAlign.center, wrap: true),
  35: TXf(169, 14, 5, 9, HAlign.center, VAlign.center),
  36: TXf(169, 14, 5, 9, HAlign.center, VAlign.center, wrap: true),
  37: TXf(169, 14, 5, 10, HAlign.center, VAlign.center),
  38: TXf(169, 14, 5, 11, HAlign.center, VAlign.center),
  39: TXf(169, 14, 5, 11, HAlign.center, VAlign.center, wrap: true),
  40: TXf(166, 14, 5, 11, HAlign.center, VAlign.center),
  41: TXf(167, 7, 0, 1, HAlign.center, VAlign.center),
  42: TXf(169, 7, 2, 1, HAlign.left, VAlign.center, wrap: true),
  43: TXf(169, 7, 2, 1, HAlign.center, VAlign.center, wrap: true),
  44: TXf(170, 7, 4, 12, HAlign.center, VAlign.center),
  52: TXf(169, 0, 4, 13, HAlign.general, VAlign.center),
  53: TXf(169, 7, 4, 14, HAlign.center, VAlign.center),
  54: TXf(170, 7, 4, 14, HAlign.center, VAlign.center),
  55: TXf(166, 7, 4, 14, HAlign.center, VAlign.center),
  56: TXf(169, 15, 7, 15, HAlign.center, VAlign.center),
  57: TXf(164, 16, 0, 1, HAlign.left, VAlign.top),
  58: TXf(164, 17, 0, 1, HAlign.left, VAlign.top),
  59: TXf(164, 4, 0, 0, HAlign.general, VAlign.center),
  60: TXf(166, 4, 0, 0, HAlign.general, VAlign.center),
  61: TXf(171, 7, 4, 16, HAlign.center, VAlign.center),
  62: TXf(164, 0, 0, 0, HAlign.general, VAlign.center),
  63: TXf(166, 0, 0, 0, HAlign.general, VAlign.center),
  64: TXf(169, 7, 2, 17, HAlign.center, VAlign.center),
  65: TXf(164, 18, 0, 0, HAlign.right, VAlign.center),
  66: TXf(166, 5, 0, 0, HAlign.general, VAlign.bottom),
};

/// Filas 1 a 11 (encabezado).
const _headRows = <TRow>[
  TRow(17.25, [6, 6, 7, 7, 7, 7, 7, 7, 7, 8, 9, 9]),
  TRow(40.5, [6, 6, 10, 10, 10, 10, 10, 10, 10, 11, 9, 9]),
  TRow(12.0, [12, 12, 12, 12, 12, 12, 12, 12, 13, 13, 13, 13]),
  TRow(12.0, [15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15]),
  TRow(12.0, [16, 17, 17, 18, 19, 20, 20, 21, 19, 20, 20, 14]),
  TRow(12.0, [18, 22, 22, 18, 19, 23, 23, 18, 19, 24, 24, 14]),
  TRow(12.0, [16, 16, 16, 18, 18, 18, 25, 25, 25, 25, 26, 25]),
  TRow(12.0, [27, 20, 20, 25, 27, 20, 20, 17, 18, 20, 20, 28]),
  TRow(12.75, [27, 20, 20, 25, 27, 20, 20, 17, 27, 29, 29, 30]),
  TRow(12.75, [31, 31, 31, 31, 31, 31, 31, 31, 31, 31, 32, 31]),
  TRow(33.75, [33, 34, 35, 36, 36, 35, 35, 37, 38, 39, 40, 38]),
];

/// Fila de un comprobante (12 a 32) y fila de totales (33).
const _dataRow = TRow(12.0, [41, 41, 42, 42, 43, 43, 43, 43, 44, 41, 44, 41]);
const _totalRow = TRow(12.0, [52, 53, 53, 54, 54, 54, 54, 54, 54, 54, 55, 56]);

/// Filas de firmas y notas (34 a 38).
const _footRows = <TRow>[
  TRow(12.0, [57, 57, 57, 57, 58, 58, 58, 58, 59, 59, 60, 61]),
  TRow(12.0, [57, 57, 57, 57, 58, 58, 58, 58, 62, 62, 63, 64]),
  TRow(12.0, [57, 57, 57, 57, 58, 58, 58, 58, 62, 62, 63, 65]),
  TRow(12.0, [14, 14, 14, 14, 14, 14, 14, 14, 62, 62, 63, 65]),
  TRow(12.0, [14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 66, 14]),
];

/// Ancho de las columnas A–L en caracteres de Excel.
const _colWidths = <double>[12.7, 12.7, 22.56, 12.7, 15.56, 10.28, 4.99, 19.85, 12.7, 11.85, 11.7, 18.14];
