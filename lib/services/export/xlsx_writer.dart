import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Estilos de celda disponibles en el libro.
enum XlsxStyle { normal, header, date, time, money, integer, boldMoney, bold }

/// Celda tipada. Los importes y fechas se guardan como valores nativos de Excel
/// (números y números de serie) para que se puedan sumar, filtrar y ordenar.
sealed class XlsxCell {
  const XlsxCell();
}

class XText extends XlsxCell {
  const XText(this.value, {this.style = XlsxStyle.normal});
  final String value;
  final XlsxStyle style;
}

class XNumber extends XlsxCell {
  const XNumber(this.value, {this.style = XlsxStyle.money});
  final num value;
  final XlsxStyle style;
}

class XDate extends XlsxCell {
  const XDate(this.value);
  final DateTime value;
}

class XTime extends XlsxCell {
  const XTime(this.hour, this.minute, [this.second = 0]);
  final int hour;
  final int minute;
  final int second;
}

class XEmpty extends XlsxCell {
  const XEmpty();
}

class XlsxSheet {
  XlsxSheet({required this.name, required this.rows, this.autoFilter = true, this.freezeHeader = true});

  final String name;
  final List<List<XlsxCell>> rows;
  final bool autoFilter;
  final bool freezeHeader;
}

/// Escritor mínimo de Office Open XML (SpreadsheetML).
///
/// Incluye: encabezados con estilo, filtros automáticos, fila superior fija,
/// ancho de columnas automático, formatos de fecha/hora/importe y varias hojas.
class XlsxWriter {
  XlsxWriter({this.dateFormat = 'dd/mm/yyyy', this.timeFormat = 'hh:mm', this.moneyFormat = '#,##0.00'});

  /// Formato Excel (p. ej. `dd/mm/yyyy`).
  final String dateFormat;
  final String timeFormat;
  final String moneyFormat;

  /// Convierte un patrón de `intl` (`dd/MM/yyyy`, `HH:mm`) a formato de Excel.
  static String excelDateFormat(String intl) => intl.replaceAll('MM', 'mm').replaceAll('yyyy', 'yyyy');
  static String excelTimeFormat(String intl) {
    if (intl.contains('a')) return 'hh:mm AM/PM';
    return intl.replaceAll('HH', 'hh');
  }

  static final _epoch = DateTime.utc(1899, 12, 30);

  static double dateSerial(DateTime d) => DateTime.utc(d.year, d.month, d.day).difference(_epoch).inDays.toDouble();

  Uint8List build(List<XlsxSheet> sheets) {
    final archive = Archive();
    void add(String name, String content) => archive.addFile(ArchiveFile.bytes(name, utf8.encode(content)));

    add('[Content_Types].xml', _contentTypes(sheets.length));
    add('_rels/.rels', _rootRels);
    add('docProps/app.xml', _appXml);
    add('docProps/core.xml', _coreXml());
    add('xl/workbook.xml', _workbook(sheets));
    add('xl/_rels/workbook.xml.rels', _workbookRels(sheets.length));
    add('xl/styles.xml', _styles());
    for (var i = 0; i < sheets.length; i++) {
      add('xl/worksheets/sheet${i + 1}.xml', _sheet(sheets[i]));
    }
    return ZipEncoder().encodeBytes(archive);
  }

  // ------------------------------------------------------------------ XML
  static String esc(String s) {
    final cleaned = s.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
    return cleaned.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
  }

  static String colName(int index) {
    var n = index + 1;
    var s = '';
    while (n > 0) {
      final m = (n - 1) % 26;
      s = String.fromCharCode(65 + m) + s;
      n = (n - 1) ~/ 26;
    }
    return s;
  }

  static String _safeSheetName(String name) {
    var n = name.replaceAll(RegExp(r'[\[\]\*\?/\\:]'), ' ').trim();
    if (n.isEmpty) n = 'Hoja';
    return n.length > 31 ? n.substring(0, 31) : n;
  }

  String _contentTypes(int n) {
    final sheets = List.generate(
      n,
      (i) =>
          '<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
    ).join();
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
        '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>'
        '$sheets</Types>';
  }

  static const _rootRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
      '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>'
      '</Relationships>';

  static const _appXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">'
      '<Application>Smart Ticket Scanner</Application></Properties>';

  String _coreXml() {
    final now = DateTime.now().toUtc().toIso8601String().split('.').first;
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
        '<dc:title>Comprobantes</dc:title><dc:creator>Smart Ticket Scanner</dc:creator>'
        '<dcterms:created xsi:type="dcterms:W3CDTF">${now}Z</dcterms:created>'
        '</cp:coreProperties>';
  }

  String _workbook(List<XlsxSheet> sheets) {
    final b = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>',
    );
    final names = <String>{};
    for (var i = 0; i < sheets.length; i++) {
      var name = _safeSheetName(sheets[i].name);
      var k = 2;
      while (!names.add(name)) {
        name = '${_safeSheetName(sheets[i].name)} $k';
        k++;
      }
      b.write('<sheet name="${esc(name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>');
    }
    b.write('</sheets>');
    final defined = StringBuffer();
    final nameList = names.toList();
    for (var i = 0; i < sheets.length; i++) {
      final s = sheets[i];
      if (!s.autoFilter || s.rows.isEmpty) continue;
      final cols = s.rows.map((r) => r.length).fold<int>(0, math.max);
      if (cols == 0) continue;
      defined.write(
        '<definedName name="_xlnm._FilterDatabase" localSheetId="$i" hidden="1">'
        '\'${esc(nameList[i])}\'!\$A\$1:\$${colName(cols - 1)}\$${s.rows.length}</definedName>',
      );
    }
    if (defined.isNotEmpty) b.write('<definedNames>$defined</definedNames>');
    b.write('</workbook>');
    return b.toString();
  }

  String _workbookRels(int n) {
    final b = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">',
    );
    for (var i = 0; i < n; i++) {
      b.write(
        '<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>',
      );
    }
    b.write(
      '<Relationship Id="rId${n + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>',
    );
    b.write('</Relationships>');
    return b.toString();
  }

  // Índices de cellXfs según XlsxStyle.
  static int styleIndex(XlsxStyle s) => switch (s) {
    XlsxStyle.normal => 0,
    XlsxStyle.header => 1,
    XlsxStyle.date => 2,
    XlsxStyle.time => 3,
    XlsxStyle.money => 4,
    XlsxStyle.integer => 5,
    XlsxStyle.boldMoney => 6,
    XlsxStyle.bold => 7,
  };

  String _styles() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<numFmts count="3">'
      '<numFmt numFmtId="164" formatCode="${esc(dateFormat)}"/>'
      '<numFmt numFmtId="165" formatCode="${esc(timeFormat)}"/>'
      '<numFmt numFmtId="166" formatCode="${esc(moneyFormat)}"/>'
      '</numFmts>'
      '<fonts count="3">'
      '<font><sz val="11"/><name val="Calibri"/><family val="2"/></font>'
      '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/><family val="2"/></font>'
      '<font><b/><sz val="11"/><name val="Calibri"/><family val="2"/></font>'
      '</fonts>'
      '<fills count="3">'
      '<fill><patternFill patternType="none"/></fill>'
      '<fill><patternFill patternType="gray125"/></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FF1F5C99"/><bgColor indexed="64"/></patternFill></fill>'
      '</fills>'
      '<borders count="2">'
      '<border><left/><right/><top/><bottom/><diagonal/></border>'
      '<border><left/><right/><top/><bottom style="thin"><color rgb="FF9E9E9E"/></bottom><diagonal/></border>'
      '</borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="8">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"><alignment vertical="center"/></xf>'
      '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="1" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
      '<xf numFmtId="166" fontId="2" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
      '<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
      '</cellXfs>'
      '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
      '</styleSheet>';

  /// Ancho visual aproximado de una celda (en caracteres).
  int _displayLength(XlsxCell c) => switch (c) {
    XText(:final value) => value.split('\n').map((l) => l.length).fold(0, math.max),
    XNumber(:final value) =>
      value.abs() >= 1000 ? value.toStringAsFixed(2).length + 2 : value.toStringAsFixed(2).length,
    XDate() => dateFormat.length,
    XTime() => timeFormat.length,
    XEmpty() => 0,
  };

  String _sheet(XlsxSheet s) {
    final cols = s.rows.map((r) => r.length).fold<int>(0, math.max);
    final b = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">',
    );
    if (cols > 0) b.write('<dimension ref="A1:${colName(cols - 1)}${math.max(1, s.rows.length)}"/>');
    b.write('<sheetViews><sheetView workbookViewId="0">');
    if (s.freezeHeader && s.rows.length > 1) {
      b.write(
        '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'
        '<selection pane="bottomLeft" activeCell="A2" sqref="A2"/>',
      );
    }
    b.write('</sheetView></sheetViews>');
    b.write('<sheetFormatPr defaultRowHeight="15"/>');

    // Ancho automático: máximo largo de contenido por columna (+ margen, con tope).
    if (cols > 0) {
      b.write('<cols>');
      for (var c = 0; c < cols; c++) {
        var maxLen = 0;
        for (final r in s.rows) {
          if (c < r.length) maxLen = math.max(maxLen, _displayLength(r[c]));
        }
        final width = (maxLen + 3).clamp(8, 60);
        b.write('<col min="${c + 1}" max="${c + 1}" width="$width" customWidth="1"/>');
      }
      b.write('</cols>');
    }

    b.write('<sheetData>');
    for (var r = 0; r < s.rows.length; r++) {
      final row = s.rows[r];
      b.write('<row r="${r + 1}">');
      for (var c = 0; c < row.length; c++) {
        final ref = '${colName(c)}${r + 1}';
        final cell = row[c];
        switch (cell) {
          case XText(:final value, :final style):
            if (value.isEmpty) {
              if (style != XlsxStyle.normal) b.write('<c r="$ref" s="${styleIndex(style)}"/>');
            } else {
              b.write(
                '<c r="$ref" t="inlineStr" s="${styleIndex(style)}"><is><t xml:space="preserve">${esc(value)}</t></is></c>',
              );
            }
          case XNumber(:final value, :final style):
            b.write('<c r="$ref" s="${styleIndex(style)}"><v>${_num(value)}</v></c>');
          case XDate(:final value):
            b.write('<c r="$ref" s="${styleIndex(XlsxStyle.date)}"><v>${_num(dateSerial(value))}</v></c>');
          case XTime(:final hour, :final minute, :final second):
            final frac = (hour * 3600 + minute * 60 + second) / 86400;
            b.write('<c r="$ref" s="${styleIndex(XlsxStyle.time)}"><v>${_num(frac)}</v></c>');
          case XEmpty():
            break;
        }
      }
      b.write('</row>');
    }
    b.write('</sheetData>');
    if (s.autoFilter && cols > 0 && s.rows.isNotEmpty) {
      b.write('<autoFilter ref="A1:${colName(cols - 1)}${s.rows.length}"/>');
    }
    b.write('<pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" header="0.3" footer="0.3"/>');
    b.write('</worksheet>');
    return b.toString();
  }

  static String _num(num v) {
    if (v is int) return v.toString();
    final d = v.toDouble();
    if (d == d.roundToDouble() && d.abs() < 1e15) return d.toInt().toString();
    return d.toString();
  }
}
