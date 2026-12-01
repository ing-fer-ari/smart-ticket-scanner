import 'dart:ui' show Size;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:smart_ticket_scanner/app.dart';
import 'package:smart_ticket_scanner/core/providers.dart';
import 'package:smart_ticket_scanner/models/receipt.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es_AR'));

  testWidgets('la pantalla principal muestra todas las acciones en español', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          allReceiptsProvider.overrideWith(
            (ref) async => <Receipt>[
              Receipt(
                id: '1',
                date: DateTime.now(),
                merchant: 'Coto',
                amountCents: 1525050,
                createdAt: DateTime.now(),
                updatedAt: DateTime.now(),
              ),
            ],
          ),
        ],
        child: const SmartTicketApp(),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in [
      'ESCANEAR TICKET',
      'ESCANEO MÚLTIPLE',
      'IMPORTAR IMAGEN',
      'HISTORIAL',
      'ESTADÍSTICAS',
      'EXPORTAR',
      'CONFIGURACIÓN',
    ]) {
      await tester.scrollUntilVisible(find.text(label), 100);
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.textContaining(r'$ 15.250,50'), findsOneWidget);
  });
}
