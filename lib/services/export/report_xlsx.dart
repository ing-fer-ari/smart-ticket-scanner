import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../ocr/amount_parser.dart';
import 'report_template.dart';

/// Excel (.xlsx) del informe de gastos idéntico a la planilla de la empresa: mismos estilos,
/// celdas combinadas, logo, filtros, fórmulas de totales y A4 horizontal en una sola hoja.
class ReportXlsx {
  static const sheetName = 'Liste';
  static const mimeType = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  /// [rows] son las filas de la planilla (con las correcciones manuales). Si [totalByHand] es
  /// true, el total de "Pesos" se escribe como valor en lugar de la fórmula de suma.
  static Uint8List build(List<List<String>> rows, {Uint8List? logoPng, bool totalByHand = false}) {
    final sheet = ReportSheet(rows);
    final ids = ReportTemplate.xfs.keys.toList()..sort();
    final xfIndex = {for (var i = 0; i < ids.length; i++) ids[i]: i + 1}; // 0 = formato por defecto

    final archive = Archive();
    void add(String name, String content) => archive.addFile(ArchiveFile.bytes(name, utf8.encode(content)));

    final hasLogo = logoPng != null;
    add('[Content_Types].xml', _contentTypes(hasLogo));
    add('_rels/.rels', _rootRels);
    add('docProps/app.xml', _app);
    add('xl/workbook.xml', _workbook(sheet));
    add('xl/_rels/workbook.xml.rels', _workbookRels);
    add('xl/styles.xml', _styles(ids));
    add('xl/worksheets/sheet1.xml', _sheet(sheet, xfIndex, hasLogo: hasLogo, totalByHand: totalByHand));
    if (hasLogo) {
      add('xl/worksheets/_rels/sheet1.xml.rels', _sheetRels);
      add('xl/drawings/drawing1.xml', _drawing);
      add('xl/drawings/_rels/drawing1.xml.rels', _drawingRels);
      archive.addFile(ArchiveFile.bytes('xl/media/image1.png', logoPng));
    }
    return Uint8List.fromList(ZipEncoder().encodeBytes(archive));
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

  static String _rgb(int argb) => argb.toRadixString(16).toUpperCase().padLeft(8, '0');

  /// Días desde el 30/12/1899 (fecha de serie de Excel).
  static int _serial(DateTime d) => d.difference(DateTime.utc(1899, 12, 30)).inDays;

  static String _num(double v) {
    var s = v.toStringAsFixed(2);
    if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    return s;
  }

  // ------------------------------------------------------------------ hoja
  static String _sheet(ReportSheet sheet, Map<int, int> xfIndex, {required bool hasLogo, required bool totalByHand}) {
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">',
      )
      ..write('<sheetPr filterMode="false"><pageSetUpPr fitToPage="true"/></sheetPr>')
      ..write('<dimension ref="A1:L${sheet.rowCount}"/>')
      ..write('<sheetViews><sheetView tabSelected="true" zoomScale="100" workbookViewId="0">')
      ..write('<selection activeCell="A1" sqref="A1"/></sheetView></sheetViews>')
      ..write('<sheetFormatPr defaultColWidth="8.70703125" defaultRowHeight="12"/>')
      ..write('<cols>');
    for (var c = 0; c < ReportSheet.columnCount; c++) {
      b.write('<col min="${c + 1}" max="${c + 1}" width="${ReportTemplate.colWidths[c]}" customWidth="true"/>');
    }
    b.write('</cols><sheetData>');

    final first = ReportSheet.firstDataRow + 1;
    final last = sheet.lastDataRow + 1;
    for (var r = 0; r < sheet.rowCount; r++) {
      b.write('<row r="${r + 1}" ht="${sheet.rowHeight(r)}" customHeight="true">');
      for (var c = 0; c < ReportSheet.columnCount; c++) {
        final ref = cellRef(r, c);
        final s = xfIndex[sheet.xfId(r, c)] ?? 0;
        final v = sheet.raw(r, c).trim();
        String? formula;
        if (r == sheet.totalRow && c == 10 && !totalByHand) formula = 'SUM(K$first:K$last)';
        if (r == sheet.totalRow && c == 8) formula = 'SUM(I$first:I$last)';
        if (formula != null) {
          final cents = AmountParser.parseToCents(v) ?? 0;
          b.write('<c r="$ref" s="$s"><f>$formula</f><v>${_num(cents / 100)}</v></c>');
          continue;
        }
        if (v.isEmpty) {
          b.write('<c r="$ref" s="$s"/>');
          continue;
        }
        if (sheet.isDateCell(r, c)) {
          final d = ReportSheet.parseDate(v);
          if (d != null) {
            b.write('<c r="$ref" s="$s"><v>${_serial(d)}</v></c>');
            continue;
          }
        }
        if (sheet.isAmountCell(r, c)) {
          final cents = AmountParser.parseToCents(v);
          if (cents != null) {
            b.write('<c r="$ref" s="$s"><v>${_num(cents / 100)}</v></c>');
            continue;
          }
        }
        if (sheet.isIntegerCell(r, c) && RegExp(r'^\d{1,9}$').hasMatch(v)) {
          b.write('<c r="$ref" s="$s"><v>$v</v></c>');
          continue;
        }
        b.write('<c r="$ref" s="$s" t="inlineStr"><is><t xml:space="preserve">${_esc(sheet.raw(r, c))}</t></is></c>');
      }
      b.write('</row>');
    }
    b.write('</sheetData>');
    b.write('<autoFilter ref="A${ReportSheet.firstDataRow}:L$last"/>');
    final merges = sheet.merges;
    b.write('<mergeCells count="${merges.length}">');
    for (final m in merges) {
      b.write('<mergeCell ref="${m.ref}"/>');
    }
    b
      ..write('</mergeCells>')
      ..write('<printOptions headings="false" gridLines="false"/>')
      ..write('<pageMargins left="0.7" right="0.7" top="0.75" bottom="0.75" header="0.511811023622047" footer="0.3"/>')
      ..write('<pageSetup paperSize="9" fitToWidth="1" fitToHeight="1" orientation="landscape"/>');
    if (hasLogo) b.write('<drawing r:id="rId1"/>');
    b.write('</worksheet>');
    return b.toString();
  }

  // ---------------------------------------------------------------- estilos
  static String _styles(List<int> ids) {
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write('<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">')
      ..write('<numFmts count="${ReportTemplate.numFmtCodes.length}">');
    ReportTemplate.numFmtCodes.forEach((id, code) => b.write('<numFmt numFmtId="$id" formatCode="${_esc(code)}"/>'));
    b.write('</numFmts><fonts count="${ReportTemplate.fonts.length}">');
    for (final f in ReportTemplate.fonts) {
      b
        ..write('<font>')
        ..write(f.bold ? '<b/>' : '')
        ..write(f.italic ? '<i/>' : '')
        ..write(f.underline ? '<u/>' : '')
        ..write('<sz val="${_num(f.size)}"/><color rgb="${_rgb(f.color)}"/><name val="${f.name}"/>')
        ..write('<family val="2"/></font>');
    }
    b.write('</fonts><fills count="${ReportTemplate.fills.length}">');
    for (var i = 0; i < ReportTemplate.fills.length; i++) {
      final color = ReportTemplate.fills[i];
      if (color != null) {
        b.write(
          '<fill><patternFill patternType="solid"><fgColor rgb="${_rgb(color)}"/><bgColor indexed="64"/></patternFill></fill>',
        );
      } else {
        b.write('<fill><patternFill patternType="${i == 1 ? 'gray125' : 'none'}"/></fill>');
      }
    }
    b.write('</fills><borders count="${ReportTemplate.borders.length}">');
    String side(String name, TSide? s) =>
        s == null ? '<$name/>' : '<$name style="${s.style}"><color rgb="${_rgb(s.color)}"/></$name>';
    for (final br in ReportTemplate.borders) {
      b
        ..write('<border>')
        ..write(side('left', br.left))
        ..write(side('right', br.right))
        ..write(side('top', br.top))
        ..write(side('bottom', br.bottom))
        ..write('<diagonal/></border>');
    }
    b
      ..write('</borders>')
      ..write('<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>')
      ..write('<cellXfs count="${ids.length + 1}"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>');
    for (final id in ids) {
      final x = ReportTemplate.xfs[id]!;
      b.write(
        '<xf numFmtId="${x.numFmt}" fontId="${x.font}" fillId="${x.fill}" borderId="${x.border}" xfId="0" '
        'applyNumberFormat="true" applyFont="true" applyFill="true" applyBorder="true" applyAlignment="true">'
        '<alignment horizontal="${x.h.name}" vertical="${x.v.name}"${x.wrap ? ' wrapText="true"' : ''}/></xf>',
      );
    }
    b
      ..write('</cellXfs>')
      ..write('<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>')
      ..write('</styleSheet>');
    return b.toString();
  }

  // ------------------------------------------------------------- estructura
  static String _contentTypes(bool logo) =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '${logo ? '<Default Extension="png" ContentType="image/png"/>' : ''}'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '${logo ? '<Override PartName="/xl/drawings/drawing1.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/>' : ''}'
      '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>'
      '</Types>';

  static const _rootRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>'
      '</Relationships>';

  static const _app =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">'
      '<Application>Smart Ticket</Application></Properties>';

  static String _workbook(ReportSheet sheet) {
    final last = sheet.lastDataRow + 1;
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="$sheetName" sheetId="1" r:id="rId1"/></sheets>'
        '<definedNames>'
        '<definedName name="_xlnm._FilterDatabase" localSheetId="0" hidden="1">$sheetName!\$A\$${ReportSheet.firstDataRow}:\$L\$$last</definedName>'
        '<definedName name="_xlnm.Print_Area" localSheetId="0">$sheetName!\$A\$1:\$L\$${sheet.rowCount}</definedName>'
        '</definedNames>'
        '<calcPr calcId="191029" fullCalcOnLoad="1"/>'
        '</workbook>';
  }

  static const _workbookRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>';

  static const _sheetRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing1.xml"/>'
      '</Relationships>';

  /// Logo en el bloque A1:B2, en la misma posición que en la planilla original.
  static const _drawing =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" '
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<xdr:oneCellAnchor><xdr:from><xdr:col>0</xdr:col><xdr:colOff>241200</xdr:colOff>'
      '<xdr:row>1</xdr:row><xdr:rowOff>56160</xdr:rowOff></xdr:from>'
      '<xdr:ext cx="1288800" cy="312200"/>'
      '<xdr:pic><xdr:nvPicPr><xdr:cNvPr id="2" name="Logo" descr="altona Diagnostics"/>'
      '<xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>'
      '<xdr:blipFill><a:blip r:embed="rId1"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill>'
      '<xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="1288800" cy="312200"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:oneCellAnchor>'
      '</xdr:wsDr>';

  static const _drawingRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image1.png"/>'
      '</Relationships>';
}
