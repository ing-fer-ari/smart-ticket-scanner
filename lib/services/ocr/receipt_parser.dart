import 'dart:math' as math;

import '../../models/parsed_receipt.dart';
import '../../models/receipt_field.dart';
import 'amount_parser.dart';
import 'cuit.dart';
import 'text_normalizer.dart';

/// Tipo de comercio inferido a partir del texto. Ajusta las reglas y sugiere categoría.
enum TicketKind { supermarket, fuel, restaurant, pharmacy, parking, toll, lodging, transport, travel, generic }

class _Row {
  _Row(this.index, this.raw) : up = TextNormalizer.upper(raw), amounts = AmountParser.findAmounts(raw);

  final int index;
  final String raw;
  final String up;
  final List<AmountToken> amounts;

  AmountToken? get last => amounts.isEmpty ? null : amounts.last;

  /// Texto sin los importes (para decidir si un renglón es "solo números").
  String get labelUp {
    var s = up;
    for (final a in amounts.reversed) {
      s = s.replaceRange(a.start, a.end, ' ' * (a.end - a.start));
    }
    return s;
  }

  bool get isMostlyNumeric => RegExp(r'[A-Z]{3,}').allMatches(labelUp.replaceAll(RegExp(r'\b(ARS|USD)\b'), '')).isEmpty;
}

class _Candidate<T> {
  _Candidate(this.value, this.score, this.row, {this.keyword = 0, this.corroborated = false});
  final T value;
  double score;
  final int row;
  int keyword; // 0 = sin palabra clave, 1 = débil, 2 = normal, 3 = fuerte
  bool corroborated;
}

/// Motor de reglas para interpretar el texto OCR de comprobantes argentinos
/// (tickets de supermercado, estaciones de servicio, restaurantes, comercios,
/// facturas A/B/C y comprobantes electrónicos).
class ReceiptParser {
  ReceiptParser({DateTime? now}) : _now = now ?? DateTime.now();

  final DateTime _now;

  // ---------------------------------------------------------------- patrones
  static final _strongTotal = RegExp(
    r'TOTAL\s*A\s*PAGAR|IMPORTE\s*TOTAL|TOTAL\s*FINAL|MONTO\s*TOTAL|TOTAL\s*(DE\s*LA\s*)?(COMPRA|VENTA|FACTURA|TICKET|OPERACION)|TOTAL\s*\$|^\W*TOTAL\b|\bTOTAL\s*:',
  );
  static final _total = RegExp(r'\bTOTAL\b|\bTOT\.|\bA\s+PAGAR\b');
  static final _importe = RegExp(r'\bIMPORTE\b(?!\s*(NETO|EXENTO|IVA|OTROS|NO\s*GRAV|GRAVADO))');
  static final _countTotal = RegExp(
    r'TOTAL\s*(DE\s*)?(ITEMS?|ARTICULOS|ARTS?\.?|UNIDADES|PRODUCTOS|BULTOS|CANT|LINEAS|PIEZAS)',
  );
  static final _subtotal = RegExp(r'SUB\s*-?\s*TOTAL|\bSUBT\b|\bSTOTAL\b');
  static final _vatRow = RegExp(r'\bIVA\b|I\.V\.A|\bIVA\d');
  static final _vatNoAmountContext = RegExp(
    r'RESPONSABLE|INSCRIPTO|CONSUMIDOR|MONOTRIB|EXENTO|CONDICION|SUJETO|CUIT|REGISTRAD',
  );
  static final _net = RegExp(r'\bNETO\b|GRAVADO|EXENTO|NO\s*GRAV');
  static final _discount = RegExp(r'DESC|\bDTO\b|BONIF|AHORRO|PROMO|REBAJA|OFERTA|CUPON\s*DESC|2X1|3X2');
  static final _taxes = RegExp(r'PERCEP|RETEN|IIBB|ING\.?\s*BR|IMP\.?\s*INT|TRIBUTO|IMPUESTO');
  static final _tendered = RegExp(r'EFECTIVO|SU\s*PAGO|PAGO\s*CON|RECIBIDO|ENTREGADO|\bABONA|\bPAGA\s*CON');
  static final _change = RegExp(r'VUELTO|\bCAMBIO\b');
  static final _tip = RegExp(r'PROPINA|SUGERID');
  static final _installments = RegExp(r'CUOTA|INTERES|RECARGO|FINANC');
  static final _unitInfo = RegExp(r'\bCANT|CANTIDAD|P\.?\s*UNIT|UNITARIO|PRECIO|\bPU\b|\bX\s*\d|\d\s*X\s');
  static final _fuelQty = RegExp(r'\bLTS?\b|LITROS|\bM3\b|\$/L|\bPPU\b');
  static final _points = RegExp(r'PUNTOS|MILLAS|SALDO');
  static final _nonMoney = RegExp(
    r'\bCAE\b|C\.A\.E|\bVTO\b|VENC|\bTEL\b|TELEFONO|\bCEL\b|WHATSAPP|\bCP\b|C\.P\.|LOTE|TERMINAL|\bAUT|CUPON\b|OPERACION|\bTRX\b|\bTARJ\.?\s*N|\bNRO\b|\bNUMERO\b|N°|Nº',
  );
  static final _paymentRow = RegExp(
    r'TARJETA|VISA|MASTER|DEBITO|CREDITO|MERCADO\s*PAGO|MERCADOPAGO|\bQR\b|TRANSFER|MAESTRO|AMEX|CABAL|NARANJA|\bMODO\b|CUENTA\s*DNI',
  );

  static final _dateNumRe = RegExp(r'(?<!\d)(\d{1,2})\s*[/\-.]\s*(\d{1,2})\s*[/\-.]\s*(\d{4}|\d{2})(?![\d])');
  static final _dateIsoRe = RegExp(r'(?<!\d)(20\d{2})-(\d{2})-(\d{2})(?!\d)');
  static final _dateTextRe = RegExp(
    r'(?<!\d)(\d{1,2})\s*(?:DE\s+)?(ENE|FEB|MAR|ABR|MAY|JUN|JUL|AGO|SEP|SET|OCT|NOV|DIC)[A-Z]*\.?\s*(?:DE\s+|/|-)?\s*(\d{4}|\d{2})(?!\d)',
  );
  static const _months = {
    'ENE': 1,
    'FEB': 2,
    'MAR': 3,
    'ABR': 4,
    'MAY': 5,
    'JUN': 6,
    'JUL': 7,
    'AGO': 8,
    'SEP': 9,
    'SET': 9,
    'OCT': 10,
    'NOV': 11,
    'DIC': 12,
  };
  static final _dateBad = RegExp(r'VTO|VENC|INICIO|INIC\.|ACTIVIDAD|DESDE|HASTA|PERIODO|NACIM|\bALTA\b|EXPIRA|VALIDO');
  static final _timeRe = RegExp(r'(?<![\d:])([01]?\d|2[0-3])\s*:\s*([0-5]\d)(?:\s*:\s*([0-5]\d))?(?![\d:])');
  static final _timeBad = RegExp(r'HORARIO|ATENCION|TURNO|LUN|MAR\s*A|VIE|SAB|DOM|\bDE\s+\d{1,2}\s*:\s*\d{2}\s*A\b');

  static final _cuitRe = RegExp(r'(?<!\d)(20|23|24|25|26|27|30|33|34)\s*[-.\s]?\s*(\d{8})\s*[-.\s]?\s*(\d)(?!\d)');
  static final _cuitLabel = RegExp(r'C\.?\s*U\.?\s*I\.?\s*T|\bCUIL\b');
  static final _customer = RegExp(
    r'CLIENTE|COMPRADOR|RECEPTOR|\bSR\.?\b|\bSRES?\b|SENOR|DESTINAT|ADQUIRENTE|APELLIDO|NOMBRE',
  );

  // -------------------------------------------------------------- API
  ParsedReceipt parse(List<String> lines) {
    final rows = <_Row>[];
    for (final l in lines) {
      final t = TextNormalizer.fixDigits(l.trim());
      if (t.isEmpty) continue;
      rows.add(_Row(rows.length, t));
    }
    final rawText = lines.join('\n');
    if (rows.isEmpty) return ParsedReceipt(rawText: rawText);

    final kind = detectKind(rows.map((r) => r.up).join('\n'));
    final conf = <ReceiptField, double>{};

    final date = _findDate(rows, conf);
    final time = _findTime(rows, conf, date?.row);
    final vat = _findVat(rows, conf);
    final total = _findTotal(rows, conf, kind, vat);
    final payment = _findPayment(rows, conf, total);
    final cuit = _findCuit(rows, conf);
    final number = _findReceiptNumber(rows, conf);
    final type = _findReceiptType(rows, conf);
    final merchant = _findMerchant(rows, conf);
    final currency = _findCurrency(rows, conf, total?.row);

    String? category;
    switch (kind) {
      case TicketKind.supermarket:
        category = 'Supermercado';
      case TicketKind.fuel:
        category = 'Combustible';
      case TicketKind.restaurant:
        category = 'Gastronomía';
      case TicketKind.pharmacy:
        category = 'Farmacia y salud';
      case TicketKind.parking:
        category = 'Estacionamiento';
      case TicketKind.toll:
        category = 'Peajes';
      case TicketKind.lodging:
        category = 'Alojamiento';
      case TicketKind.transport:
        category = 'Transporte';
      case TicketKind.travel:
        category = 'Viajes';
      case TicketKind.generic:
        category = null;
    }
    if (category != null) conf[ReceiptField.category] = 0.7;

    // Validación cruzada: si el IVA supera al total, el IVA es dudoso.
    if (vat != null && total != null && vat >= total.value) {
      conf[ReceiptField.vat] = math.min(conf[ReceiptField.vat] ?? 0.5, 0.3);
    }

    return ParsedReceipt(
      date: date?.value,
      time: time,
      merchant: merchant,
      amountCents: total?.value,
      currency: currency,
      cuit: cuit,
      receiptNumber: number,
      receiptType: type,
      vatCents: vat,
      paymentMethod: payment,
      category: category,
      confidence: conf,
      rawText: rawText,
    );
  }

  // ---------------------------------------------------------- tipo de ticket
  static TicketKind detectKind(String up) {
    int score(Map<RegExp, int> rules) => rules.entries.fold(0, (s, e) => s + (e.key.hasMatch(up) ? e.value : 0));
    final scores = {
      TicketKind.fuel: score({
        RegExp(r'\bYPF\b|\bSHELL\b|\bAXION\b|\bPUMA\s*ENERGY|\bGULF\b'): 3,
        RegExp(
          r'COMBUSTIBLE|NAFTA|GASOIL|DIESEL|INFINIA|V-?POWER|QUANTIUM|EURODIESEL|ESTACION\s*DE\s*SERVICIO|SURTIDOR|\bGNC\b',
        ): 2,
        RegExp(r'\bLTS?\b|LITROS'): 1,
      }),
      TicketKind.supermarket: score({
        RegExp(r'SUPERMERCADO|HIPERMERCADO|AUTOSERVICIO|MAYORISTA'): 2,
        RegExp(
          r'\bCOTO\b|CARREFOUR|\bJUMBO\b|\bDISCO\b|\bVEA\b|CHANGOMAS|LA\s*ANONIMA|WALMART|\bMAKRO\b|\bVITAL\b|YAGUAR|MAXICONSUMO|SUPERMERCADOS\s*DIA|\bDIA\s*%',
        ): 3,
        RegExp(r'\bKG\b|ALMACEN|LACTEOS|VERDULERIA|FIAMBRERIA'): 1,
      }),
      TicketKind.restaurant: score({
        RegExp(r'RESTAURANT|\bRESTO\b|PARRILLA|PIZZERIA|CERVECERIA|CONFITERIA|HELADERIA|BODEGON|CANTINA'): 3,
        RegExp(r'\bMOZO\b|\bMESA\s*:?\s*\d|CUBIERTO|PROPINA|COMENSAL|SERVICIO\s*DE\s*MESA'): 2,
        RegExp(r'\bCAFE\b|\bBAR\b|MC\s*DONALD|BURGER|STARBUCKS|HAVANNA|DELIVERY'): 2,
      }),
      TicketKind.pharmacy: score({
        RegExp(r'FARMACIA|FARMACITY|DROGUERIA'): 3,
        RegExp(r'MEDICAMENTO|OBRA\s*SOCIAL|PERFUMERIA|RECETA'): 1,
      }),
      TicketKind.parking: score({
        RegExp(r'ESTACIONAMIENTO|COCHERA|PARKING|PLAYA\s*DE\s*ESTAC|GARAGE|GARAJE'): 4,
        RegExp(r'PATENTE|DOMINIO|INGRESO\s*:?\s*\d|EGRESO|PERMANENCIA|ESTADIA'): 2,
      }),
      TicketKind.toll: score({
        RegExp(
          r'PEAJE|AUSA|AUBASA|AUTOPISTAS?\s*DEL\s*SOL|AUSOL|CORREDORES\s*VIALES|AUTOVIA|TELEPEAJE|CATEGORIA\s*:?\s*\d',
        ): 4,
        RegExp(r'CABINA|VIA\s*:?\s*\d|ESTACION\s*DE\s*PEAJE'): 2,
      }),
      TicketKind.lodging: score({
        RegExp(r'HOTEL|HOSTEL|HOSTERIA|HOSPEDAJE|ALOJAMIENTO|APART\s*HOTEL|POSADA|CABANAS?'): 4,
        RegExp(r'CHECK[\s-]*(IN|OUT)|HABITACION|NOCHES?|HUESPED|PERNOCTE'): 2,
      }),
      TicketKind.transport: score({
        RegExp(r'TAXI|RADIO\s*TAXI|REMIS|UBER|CABIFY|DIDI|SUBE|COLECTIVO|SUBTE|TRASLADO'): 4,
        RegExp(r'VIAJE|KM|ORIGEN|DESTINO|CHOFER|CONDUCTOR'): 1,
      }),
      TicketKind.travel: score({
        RegExp(
          r'AEROLINEAS|FLYBONDI|JETSMART|LATAM|VUELO|PASAJES?\s*(AEREOS?|DE\s*OMNIBUS|DE\s*MICRO)|BOARDING|TARJETA\s*DE\s*EMBARQUE|AEROPUERTO|AEP|EZE|TERMINAL\s*DE\s*OMNIBUS|MICRO|BUQUEBUS',
        ): 4,
        RegExp(r'ASIENTO|TASA\s*AEROPORTUARIA|EQUIPAJE'): 2,
      }),
    };
    var best = TicketKind.generic;
    var bestScore = 1;
    scores.forEach((k, v) {
      if (v > bestScore) {
        best = k;
        bestScore = v;
      }
    });
    return best;
  }

  // ------------------------------------------------------------------ total
  _Candidate<int>? _findTotal(List<_Row> rows, Map<ReceiptField, double> conf, TicketKind kind, int? vatCents) {
    final n = rows.length;
    final cands = <_Candidate<int>>[];

    int keywordLevel(String up) {
      if (_countTotal.hasMatch(up) || _subtotal.hasMatch(up)) return 0;
      if (_strongTotal.hasMatch(up)) return 3;
      if (_total.hasMatch(up)) return 2;
      if (_importe.hasMatch(up)) return 1;
      return 0;
    }

    double penalty(String up) {
      var p = 0.0;
      if (_countTotal.hasMatch(up)) p -= 12;
      if (_subtotal.hasMatch(up)) p -= 9;
      if (_vatRow.hasMatch(up)) p -= 9;
      if (_net.hasMatch(up)) p -= 9;
      if (_discount.hasMatch(up)) p -= 9;
      if (_taxes.hasMatch(up)) p -= 8;
      if (_change.hasMatch(up)) p -= 10;
      if (_tendered.hasMatch(up)) p -= 6;
      if (_tip.hasMatch(up)) p -= 8;
      if (_installments.hasMatch(up)) p -= 6;
      if (_unitInfo.hasMatch(up)) p -= 4;
      if (_fuelQty.hasMatch(up)) p -= 5;
      if (_points.hasMatch(up)) p -= 8;
      if (_nonMoney.hasMatch(up)) p -= 10;
      if (_paymentRow.hasMatch(up)) p -= 2;
      if (RegExp(r'CUBIERTO').hasMatch(up)) p -= 3;
      return p;
    }

    for (var i = 0; i < n; i++) {
      final r = rows[i];
      final kw = keywordLevel(r.up);
      final pen = penalty(r.up);
      AmountToken? token = r.last;
      var fromNext = false;
      // Etiqueta "TOTAL" sin importe: el valor suele estar en el renglón siguiente.
      if (token == null && kw >= 2 && i + 1 < n && rows[i + 1].isMostlyNumeric && rows[i + 1].last != null) {
        token = rows[i + 1].last;
        fromNext = true;
      }
      if (token == null || token.cents <= 0) continue;
      var score = 0.0;
      score += const [0.0, 4.0, 7.0, 10.0][kw];
      score += pen;
      score += n > 1 ? 2.0 * i / (n - 1) : 0;
      if (token.hasDecimals) score += 0.5;
      if (token.hasCurrencySymbol) score += 0.5;
      if (!token.hasDecimals && !token.hasCurrencySymbol && kw == 0) score -= 3;
      if (fromNext) score -= 0.5;
      if (kind == TicketKind.fuel && kw == 1) score += 2; // "IMPORTE" en estaciones de servicio
      cands.add(_Candidate(token.cents, score, fromNext ? i + 1 : i, keyword: kw));
    }
    if (cands.isEmpty) return null;

    // ---- Corroboraciones
    final paymentAmounts = <int>{};
    int? cash;
    int? change;
    int? subtotal;
    var discounts = 0;
    int? net;
    for (final r in rows) {
      final a = r.last;
      if (a == null) continue;
      if (_paymentRow.hasMatch(r.up) && !_installments.hasMatch(r.up)) paymentAmounts.add(a.cents);
      if (_change.hasMatch(r.up)) {
        change = a.cents;
      } else if (_tendered.hasMatch(r.up)) {
        cash = a.cents;
      }
      if (_subtotal.hasMatch(r.up)) subtotal = a.cents;
      if (_discount.hasMatch(r.up)) discounts += a.cents.abs();
      if (_net.hasMatch(r.up) && RegExp(r'GRAVADO|NETO').hasMatch(r.up)) net = a.cents;
    }
    final counts = <int, int>{};
    for (final c in cands) {
      counts[c.value] = (counts[c.value] ?? 0) + 1;
    }
    final maxPlausible = cands.where((c) => c.score > -3).map((c) => c.value).fold<int>(0, math.max);

    for (final c in cands) {
      final rowUp = rows[c.row].up;
      if (paymentAmounts.contains(c.value) && !_paymentRow.hasMatch(rowUp)) {
        c.score += 3;
        c.corroborated = true;
      }
      if (cash != null && change != null && cash - change == c.value) {
        c.score += 4;
        c.corroborated = true;
      }
      if (cash != null && change == null && cash == c.value && !_tendered.hasMatch(rowUp)) {
        c.score += 1;
      }
      if (subtotal != null && discounts > 0 && subtotal - discounts == c.value) {
        c.score += 3;
        c.corroborated = true;
      }
      if (net != null && vatCents != null && (net + vatCents - c.value).abs() <= 2) {
        c.score += 3;
        c.corroborated = true;
      }
      if ((counts[c.value] ?? 0) >= 2) c.score += 1;
      if (c.value == maxPlausible) c.score += 1;
    }

    cands.sort((a, b) => b.score.compareTo(a.score));
    final best = cands.first;
    // Margen frente al mejor candidato con OTRO valor.
    final second = cands
        .skip(1)
        .where((c) => c.value != best.value)
        .map((c) => c.score)
        .fold<double?>(null, (p, s) => p ?? s);
    final margin = second == null ? 10.0 : best.score - second;

    var c = const [0.4, 0.62, 0.8, 0.86][best.keyword];
    if (best.corroborated) c += 0.1;
    if (margin >= 3) {
      c += 0.05;
    } else if (margin < 1) {
      c -= 0.2;
    }
    if (best.score < 0) c = math.min(c, 0.35);
    conf[ReceiptField.amount] = c.clamp(0.1, 0.98);
    return best;
  }

  // ------------------------------------------------------------------ fecha
  _Candidate<DateTime>? _findDate(List<_Row> rows, Map<ReceiptField, double> conf) {
    final n = rows.length;
    final cands = <_Candidate<DateTime>>[];

    void add(DateTime? d, _Row r, {bool fourDigitYear = true}) {
      if (d == null) return;
      var score = 1.0;
      var kw = 0;
      if (RegExp(r'FECHA|\bF\.?\s*EMIS|EMISION|\bFEC\b').hasMatch(r.up)) {
        score += 4;
        kw = 2;
      }
      if (_dateBad.hasMatch(r.up)) score -= 6;
      score += 1 - r.index / math.max(1, n);
      if (fourDigitYear) score += 0.5;
      if (d.isAfter(_now.add(const Duration(days: 2)))) score -= 4;
      cands.add(_Candidate(d, score, r.index, keyword: kw));
    }

    for (final r in rows) {
      for (final m in _dateIsoRe.allMatches(r.up)) {
        add(_mkDate(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!)), r);
      }
      final noIso = r.up.replaceAll(_dateIsoRe, ' ');
      for (final m in _dateNumRe.allMatches(noIso)) {
        final y = _year(m[3]!);
        add(_mkDate(y, int.parse(m[2]!), int.parse(m[1]!)), r, fourDigitYear: m[3]!.length == 4);
      }
      for (final m in _dateTextRe.allMatches(r.up)) {
        final month = _months[m[2]!];
        if (month == null) continue;
        add(_mkDate(_year(m[3]!), month, int.parse(m[1]!)), r, fourDigitYear: m[3]!.length == 4);
      }
    }
    if (cands.isEmpty) return null;
    cands.sort((a, b) => b.score.compareTo(a.score));
    final best = cands.first;
    final distinct = cands.where((c) => c.score > -2).map((c) => c.value).toSet().length;
    double c;
    if (best.keyword > 0 && best.score > 3) {
      c = 0.93;
    } else if (distinct <= 1) {
      c = 0.82;
    } else {
      c = 0.6;
    }
    if (best.value.isAfter(_now.add(const Duration(days: 2)))) c = 0.3;
    if (best.score < 0) c = math.min(c, 0.35);
    conf[ReceiptField.date] = c;
    return best;
  }

  int _year(String y) {
    final v = int.parse(y);
    if (y.length == 2) return 2000 + v;
    return v;
  }

  DateTime? _mkDate(int y, int m, int d) {
    if (y < 2000 || y > _now.year + 1 || m < 1 || m > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, m, d);
    if (dt.month != m || dt.day != d) return null;
    return dt;
  }

  // ------------------------------------------------------------------ hora
  String? _findTime(List<_Row> rows, Map<ReceiptField, double> conf, int? dateRow) {
    final cands = <_Candidate<String>>[];
    for (final r in rows) {
      for (final m in _timeRe.allMatches(r.up)) {
        final h = int.parse(m[1]!);
        final min = int.parse(m[2]!);
        final s = m[3] == null ? 0 : int.parse(m[3]!);
        final value =
            '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
        var score = 1.0;
        var kw = 0;
        if (RegExp(r'\bHORA\b|\bHS\b|\bHRS?\b').hasMatch(r.up)) {
          score += 4;
          kw = 2;
        }
        if (dateRow != null && (r.index - dateRow).abs() <= 1) score += 2;
        if (m[3] != null) score += 0.5;
        if (_timeBad.hasMatch(r.up)) score -= 5;
        cands.add(_Candidate(value, score, r.index, keyword: kw));
      }
    }
    if (cands.isEmpty) return null;
    cands.sort((a, b) => b.score.compareTo(a.score));
    final best = cands.first;
    final distinct = cands.where((c) => c.score > 0).map((c) => c.value).toSet().length;
    double c;
    if (best.keyword > 0) {
      c = 0.9;
    } else if (best.score >= 3) {
      c = 0.85;
    } else if (distinct <= 1) {
      c = 0.72;
    } else {
      c = 0.55;
    }
    if (best.score < 0) c = 0.3;
    conf[ReceiptField.time] = c;
    return best.value;
  }

  // ------------------------------------------------------------------- CUIT
  String? _findCuit(List<_Row> rows, Map<ReceiptField, double> conf) {
    final n = rows.length;
    final cands = <_Candidate<String>>[];
    for (final r in rows) {
      final prevUp = r.index > 0 ? rows[r.index - 1].up : '';
      for (final m in _cuitRe.allMatches(r.up)) {
        final digits = '${m[1]}${m[2]}${m[3]}';
        final valid = Cuit.isValid(digits);
        final labeled = _cuitLabel.hasMatch(r.up);
        if (!valid && !labeled) continue;
        var score = 0.0;
        if (labeled) score += 4;
        if (valid) score += 5;
        if (!valid) score -= 5;
        if (_customer.hasMatch(r.up) || _customer.hasMatch(prevUp)) score -= 6;
        score += 2 * (1 - r.index / math.max(1, n));
        cands.add(_Candidate(Cuit.format(digits), score, r.index, keyword: labeled ? 2 : 0, corroborated: valid));
      }
    }
    if (cands.isEmpty) return null;
    cands.sort((a, b) => b.score.compareTo(a.score));
    final best = cands.first;
    double c;
    if (!best.corroborated) {
      c = 0.35;
    } else if (_customer.hasMatch(rows[best.row].up)) {
      c = 0.55;
    } else if (best.keyword > 0) {
      c = 0.95;
    } else {
      c = 0.8;
    }
    conf[ReceiptField.cuit] = c;
    return best.value;
  }

  // ------------------------------------------------------- Nº comprobante
  String? _findReceiptNumber(List<_Row> rows, Map<ReceiptField, double> conf) {
    final skip = RegExp(
      r'\bCAE\b|C\.A\.E|CUIT|IIBB|ING\.?\s*BR|\bTEL|CLIENTE|SOCIO|TARJETA|\bAUT|LOTE|CUPON|TERMINAL|OPERACION|\bTRX|COMERCIO\s*N',
    );
    final pvNum = RegExp(r'(?<!\d)(\d{4,5})\s*-\s*(\d{8})(?!\d)');
    final pvLabeled = RegExp(
      r'(?:P\.?\s*V\.?|PTO\.?\s*(?:DE\s*)?(?:VTA|VENTA)\.?|PUNTO\s*DE\s*VENTA)\s*(?:N[RO°º]*\.?)?\s*:?\s*(\d{1,5})\D{1,30}?(?:N[RO°º]+\.?|NUMERO|NUM\.?|COMP\.?\s*N[RO°º]*\.?)\s*(?:T\.?|TICKET|COMP\.?)?\s*:?\s*(\d{1,8})(?!\d)',
    );
    final labeled = RegExp(
      r'(?:TICKET|TIQUE|COMPROBANTE|COMP|FACTURA|FAC|FACT)\.?\s*(?:N[RO°º]*\.?|NUMERO|NUM\.?|#)\s*:?\s*(\d{4,8})(?!\d)',
    );
    final loose = RegExp(r'\bN(?:RO|°|º|O)\.?\s*:?\s*(\d{6,8})(?!\d)');

    String pad(String pv, String num) => '${pv.padLeft(pv.length > 4 ? 5 : 4, '0')}-${num.padLeft(8, '0')}';

    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      if (skip.hasMatch(r.up)) continue;
      final m = pvNum.firstMatch(r.up);
      if (m != null) {
        conf[ReceiptField.receiptNumber] = 0.88;
        return pad(m[1]!, m[2]!);
      }
      final joined = i + 1 < rows.length ? '${r.up}  ${rows[i + 1].up}' : r.up;
      final m2 =
          pvLabeled.firstMatch(r.up) ??
          (RegExp(r'P\.?\s*V|PTO|PUNTO').hasMatch(r.up) ? pvLabeled.firstMatch(joined) : null);
      if (m2 != null) {
        conf[ReceiptField.receiptNumber] = 0.85;
        return pad(m2[1]!, m2[2]!);
      }
    }
    for (final r in rows) {
      if (skip.hasMatch(r.up)) continue;
      final m = labeled.firstMatch(r.up);
      if (m != null) {
        conf[ReceiptField.receiptNumber] = 0.65;
        return m[1]!;
      }
    }
    for (final r in rows) {
      if (skip.hasMatch(r.up)) continue;
      final m = loose.firstMatch(r.up);
      if (m != null) {
        conf[ReceiptField.receiptNumber] = 0.45;
        return m[1]!;
      }
    }
    return null;
  }

  // ------------------------------------------------------- tipo comprobante
  static const _afipCodes = {
    1: 'Factura A',
    2: 'Nota de débito',
    3: 'Nota de crédito A',
    6: 'Factura B',
    7: 'Nota de débito',
    8: 'Nota de crédito B',
    11: 'Factura C',
    12: 'Nota de débito',
    13: 'Nota de crédito C',
    51: 'Factura M',
    81: 'Tique Factura A',
    82: 'Tique Factura B',
    83: 'Tique',
    111: 'Tique Factura C',
  };

  String? _findReceiptType(List<_Row> rows, Map<ReceiptField, double> conf) {
    final all = rows.map((r) => r.up).join('\n');
    RegExpMatch? m;

    if ((m = RegExp(r'NOTA\s*DE\s*CREDITO\s*(?:ELECTRONICA\s*)?["\x27(]?\s*([ABC])\b').firstMatch(all)) != null) {
      conf[ReceiptField.receiptType] = 0.9;
      return 'Nota de crédito ${m![1]}';
    }
    if (RegExp(r'NOTA\s*DE\s*DEBITO').hasMatch(all)) {
      conf[ReceiptField.receiptType] = 0.85;
      return 'Nota de débito';
    }
    if ((m = RegExp(r'(?:TIQUE|TICKET)\s*-?\s*FACTURA\s*["\x27(]?\s*([ABC])\b').firstMatch(all)) != null) {
      conf[ReceiptField.receiptType] = 0.92;
      return 'Tique Factura ${m![1]}';
    }
    if ((m = RegExp(r'\bFACTURA\s*(?:ELECTRONICA\s*)?(?:TIPO\s*)?["\x27(]?\s*([ABCM])\b(?![A-Z])').firstMatch(all)) !=
            null ||
        (m = RegExp(r'\bFAC(?:T)?\.?\s*([ABC])\b(?![A-Z])').firstMatch(all)) != null) {
      conf[ReceiptField.receiptType] = 0.9;
      return 'Factura ${m![1]}';
    }
    final code = RegExp(r'COD(?:IGO)?\.?\s*(?:N[RO°º]*\.?)?\s*:?\s*0*(\d{1,3})\b').firstMatch(all);
    if (code != null) {
      final t = _afipCodes[int.parse(code[1]!)];
      if (t != null) {
        conf[ReceiptField.receiptType] = 0.85;
        return t;
      }
    }
    if (RegExp(r'\bFACTURA\b').hasMatch(all)) {
      for (final r in rows.take(12)) {
        final t = r.up.trim();
        final lm = RegExp(r'^["\x27\[(]?\s*([ABC])\s*["\x27\])]?$').firstMatch(t);
        if (lm != null) {
          conf[ReceiptField.receiptType] = 0.6;
          return 'Factura ${lm[1]}';
        }
      }
    }
    if (RegExp(r'NO\s*VALIDO\s*COMO\s*FACTURA|DOCUMENTO\s*NO\s*VALIDO|NO\s*FISCAL').hasMatch(all)) {
      conf[ReceiptField.receiptType] = 0.8;
      return 'Ticket no fiscal';
    }
    if (RegExp(r'\bRECIBO\b').hasMatch(all)) {
      conf[ReceiptField.receiptType] = 0.6;
      return 'Recibo';
    }
    if (RegExp(r'\bTIQUE\b|\bTICKET\b').hasMatch(all)) {
      conf[ReceiptField.receiptType] = 0.6;
      return 'Tique';
    }
    return null;
  }

  // ------------------------------------------------------------------- IVA
  int? _findVat(List<_Row> rows, Map<ReceiptField, double> conf) {
    int? explicitTotal;
    final parts = <int>[];
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      if (!_vatRow.hasMatch(r.up)) continue;
      if (_vatNoAmountContext.hasMatch(r.up) && !RegExp(r'CONTENIDO').hasMatch(r.up)) continue;
      var token = r.last;
      if (token == null && i + 1 < rows.length && rows[i + 1].isMostlyNumeric) token = rows[i + 1].last;
      if (token == null || token.cents <= 0) continue;
      if (RegExp(r'TOTAL\s*(DE\s*)?IVA|IVA\s*TOTAL|IVA\s*CONTENIDO').hasMatch(r.up)) {
        explicitTotal = token.cents;
      } else if (!parts.contains(token.cents)) {
        parts.add(token.cents);
      }
    }
    if (explicitTotal != null) {
      conf[ReceiptField.vat] = 0.88;
      return explicitTotal;
    }
    if (parts.isEmpty) return null;
    conf[ReceiptField.vat] = parts.length == 1 ? 0.8 : 0.7;
    return parts.fold<int>(0, (a, b) => a + b);
  }

  // ---------------------------------------------------------- método de pago
  static final _paymentRules = <MapEntry<RegExp, String>>[
    MapEntry(
      RegExp(r'MERCADO\s*PAGO|MERCADOPAGO|\bMP\b|\bQR\b|\bMODO\b|BILLETERA|CUENTA\s*DNI|\bUALA\b|NARANJA\s*X'),
      'Mercado Pago / QR',
    ),
    MapEntry(RegExp(r'DEBITO|\bDEB\.|MAESTRO|ELECTRON|DEBIT'), 'Tarjeta de débito'),
    MapEntry(
      RegExp(
        r'(?<!NOTA\s{0,3}DE\s{0,3})CREDITO(?!\s*FISCAL)|\bCRED\.|\bVISA\b|MASTER\s*CARD|MASTERCARD|\bAMEX\b|AMERICAN\s*EXPRESS|\bCABAL\b|\bNARANJA\b|\bNATIVA\b|DINERS|\bCUOTAS?\b',
      ),
      'Tarjeta de crédito',
    ),
    MapEntry(RegExp(r'TRANSFERENCIA|\bTRANSF\.|\bCBU\b|\bALIAS\b'), 'Transferencia'),
    MapEntry(RegExp(r'CTA\.?\s*CTE|CUENTA\s*CORRIENTE'), 'Cuenta corriente'),
    MapEntry(RegExp(r'EFECTIVO|\bCASH\b'), 'Efectivo'),
  ];

  String? _findPayment(List<_Row> rows, Map<ReceiptField, double> conf, _Candidate<int>? total) {
    String? firstMatch;
    for (final rule in _paymentRules) {
      for (final r in rows) {
        if (!rule.key.hasMatch(r.up)) continue;
        if (rule.value == 'Tarjeta de débito' && RegExp(r'NOTA\s*DE\s*DEBITO').hasMatch(r.up)) continue;
        if (total != null && r.last?.cents == total.value) {
          conf[ReceiptField.paymentMethod] = 0.88;
          return rule.value;
        }
        firstMatch ??= rule.value;
      }
    }
    if (firstMatch != null) {
      conf[ReceiptField.paymentMethod] = 0.72;
      return firstMatch;
    }
    if (rows.any((r) => RegExp(r'\bCONTADO\b').hasMatch(r.up))) {
      conf[ReceiptField.paymentMethod] = 0.5;
      return 'Efectivo';
    }
    return null;
  }

  // ---------------------------------------------------------------- comercio
  static final _brands = <RegExp, String>{
    RegExp(r'\bCOTO\b'): 'Coto',
    RegExp(r'CARREFOUR'): 'Carrefour',
    RegExp(r'\bJUMBO\b'): 'Jumbo',
    RegExp(r'\bDISCO\b'): 'Disco',
    RegExp(r'\bVEA\b'): 'Vea',
    RegExp(r'SUPERMERCADOS\s*DIA|\bDIA\s*%|\bDIA\s*ARGENTINA'): 'Día',
    RegExp(r'CHANGOMAS|CHANGO\s*MAS'): 'ChangoMás',
    RegExp(r'LA\s*ANONIMA'): 'La Anónima',
    RegExp(r'WALMART'): 'Walmart',
    RegExp(r'\bMAKRO\b'): 'Makro',
    RegExp(r'MAXICONSUMO'): 'Maxiconsumo',
    RegExp(r'\bYPF\b'): 'YPF',
    RegExp(r'\bSHELL\b'): 'Shell',
    RegExp(r'\bAXION\b'): 'Axion',
    RegExp(r'PUMA\s*ENERGY'): 'Puma Energy',
    RegExp(r'FARMACITY'): 'Farmacity',
    RegExp(r'MC\s*DONALD'): "McDonald's",
    RegExp(r'BURGER\s*KING'): 'Burger King',
    RegExp(r'STARBUCKS'): 'Starbucks',
    RegExp(r'HAVANNA'): 'Havanna',
    RegExp(r'FRAVEGA'): 'Frávega',
    RegExp(r'MUSIMUNDO'): 'Musimundo',
    RegExp(r'\bEASY\b'): 'Easy',
    RegExp(r'SODIMAC'): 'Sodimac',
  };

  static final _merchantSkip = RegExp(
    r'CUIT|C\.U\.I\.T|\bIVA\b|I\.V\.A|ING\.?\s*BR|IIBB|INICIO|INIC\.|ACTIVIDAD|FACTURA|TIQUE|TICKET|ORIGINAL|DUPLICADO|TRIPLICADO|CONSUMIDOR|RESPONSABLE|MONOTRIB|\bP\.?\s*V\b|\bPTO\b|\bNRO\b|N°|Nº|\bCOD\.|DOMICILIO|DIRECCION|\bAV\.?\b|AVENIDA|\bCALLE\b|\bTEL|\bCEL\b|WWW|HTTP|@|\.COM|BIENVENID|GRACIAS|FECHA|\bHORA\b|\bCAJA\b|CAJERO|VENDEDOR|C\.P\.|\bCP\b|LOCALIDAD|PROVINCIA|BUENOS\s*AIRES|\bCABA\b|CAPITAL\s*FEDERAL|DOCUMENTO|DEFENSA|\bCAE\b|COMPROBANTE|\bTOTAL\b|\bPISO\b|\bLOCAL\b|SUCURSAL',
  );
  static final _companySuffix = RegExp(
    r'\bS\.?\s?A\.?(\s?S\.?)?$|\bS\.?\s?A\.?\s|\bS\.?\s?R\.?\s?L\b|\bS\.?\s?A\.?\s?S\b|\bS\.?\s?H\.?$|\bSOC\.|\bSOCIEDAD\b|\bLTDA\b',
  );

  String? _findMerchant(List<_Row> rows, Map<ReceiptField, double> conf) {
    for (final r in rows) {
      final m = RegExp(r'RAZON\s*SOCIAL\s*:?\s*(.+)$').firstMatch(r.up);
      if (m != null && m[1]!.trim().length >= 3) {
        conf[ReceiptField.merchant] = 0.85;
        return _clean(r.raw.substring(r.raw.length - m[1]!.length));
      }
    }
    for (var i = 0; i < rows.length; i++) {
      for (final e in _brands.entries) {
        if (e.key.hasMatch(rows[i].up)) {
          conf[ReceiptField.merchant] = i < 8 ? 0.9 : 0.75;
          return e.value;
        }
      }
    }
    final top = rows.take(8).toList();
    _Row? first;
    for (final r in top) {
      if (!_merchantCandidate(r)) continue;
      if (_companySuffix.hasMatch(r.up.trim())) {
        conf[ReceiptField.merchant] = 0.75;
        return _clean(r.raw);
      }
      first ??= r;
    }
    if (first != null) {
      conf[ReceiptField.merchant] = 0.55;
      return _clean(first.raw);
    }
    return null;
  }

  bool _merchantCandidate(_Row r) {
    final t = r.up.trim();
    if (t.length < 3 || t.length > 45) return false;
    if (_merchantSkip.hasMatch(t)) return false;
    if (r.amounts.isNotEmpty && r.amounts.any((a) => a.hasDecimals)) return false;
    final letters = RegExp(r'[A-Z]').allMatches(t).length;
    final digits = RegExp(r'\d').allMatches(t).length;
    if (letters < 3 || digits > letters) return false;
    if (!RegExp(r'[A-Z]{3,}').hasMatch(t)) return false;
    return true;
  }

  String _clean(String s) => s.replaceAll(RegExp(r'\s{2,}'), ' ').replaceAll(RegExp(r'^[\W_]+|[\W_]+$'), '').trim();

  // ---------------------------------------------------------------- moneda
  String _findCurrency(List<_Row> rows, Map<ReceiptField, double> conf, int? totalRow) {
    String? detect(String up) {
      if (RegExp(r'US\$|U\$S|\bUSD\b|DOLAR').hasMatch(up)) return 'USD';
      if (RegExp(r'€|\bEUR\b|\bEUROS?\b').hasMatch(up)) return 'EUR';
      if (RegExp(r'R\$|\bBRL\b|\bREAIS\b').hasMatch(up)) return 'BRL';
      if (RegExp(r'\$|\bARS\b|\bPESOS\b').hasMatch(up)) return 'ARS';
      return null;
    }

    if (totalRow != null) {
      final c = detect(rows[totalRow].up);
      if (c != null) {
        conf[ReceiptField.currency] = 0.92;
        return c;
      }
    }
    final found = <String, int>{};
    for (final r in rows) {
      final c = detect(r.up);
      if (c != null) found[c] = (found[c] ?? 0) + 1;
    }
    if (found.isEmpty) {
      conf[ReceiptField.currency] = 0.7;
      return 'ARS';
    }
    final best = found.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    conf[ReceiptField.currency] = found.length == 1 ? 0.88 : 0.6;
    return best;
  }
}
