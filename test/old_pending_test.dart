import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pacoti/models/package.dart';
import 'package:pacoti/models/package_status.dart';
import 'package:pacoti/screens/home_screen.dart';
import 'package:pacoti/utils/old_pending.dart';

Package _package({
  required PackageStatus status,
  required DateTime receivedAt,
}) {
  final now = DateTime.now();
  return Package(
    id: 'pkg-1',
    deliveryTypeName: 'Correios',
    status: status,
    receivedAt: receivedAt,
    createdAt: now,
    updatedAt: now,
  );
}

/// Stub: devolve uma encomenda antiga ('recebido' há 8 dias) para
/// qualquer leitura da tabela protocolos e lista vazia para o resto.
/// Sem ele o card Pendências não aparece (contagem 0) e o toque
/// não pode ser testado.
class _OldPackageHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = request.url.path.contains('protocolos')
        ? jsonEncode([
            {
              'id': 'pkg-old',
              'morador_id': 'res-1',
              'codigo_encomenda': 'BR123',
              'tipo_entrega_id': 'type-1',
              'status': 'recebido',
              'data_recebimento': DateTime.now()
                  .subtract(const Duration(days: 8))
                  .toUtc()
                  .toIso8601String(),
              'created_at': DateTime.now().toUtc().toIso8601String(),
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            },
          ])
        : '[]';
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      headers: {'content-type': 'application/json'},
    );
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test-publishable-key',
      httpClient: _OldPackageHttpClient(),
    );
  });

  group('OldPending.isOld', () {
    // Task 7 (1.0.38+39): o filtro "7+ dias" retorna só os pacotes
    // antigos pendentes — recebido E criado há 7 dias ou mais.
    // Falha antes da task (não existe OldPending) e passa depois.
    test('recebido há 8 dias é antigo', () {
      final now = DateTime.now();
      expect(
        OldPending.isOld(
          _package(
            status: PackageStatus.recebido,
            receivedAt: now.subtract(const Duration(days: 8)),
          ),
          now,
        ),
        isTrue,
      );
    });

    test('recebido há 7 dias é antigo', () {
      final now = DateTime.now();
      expect(
        OldPending.isOld(
          _package(
            status: PackageStatus.recebido,
            receivedAt: now.subtract(const Duration(days: 7)),
          ),
          now,
        ),
        isTrue,
      );
    });

    test('recebido há 6 dias não é antigo', () {
      final now = DateTime.now();
      expect(
        OldPending.isOld(
          _package(
            status: PackageStatus.recebido,
            receivedAt: now.subtract(const Duration(days: 6)),
          ),
          now,
        ),
        isFalse,
      );
    });

    test('recebido hoje não é antigo', () {
      final now = DateTime.now();
      expect(
        OldPending.isOld(
          _package(status: PackageStatus.recebido, receivedAt: now),
          now,
        ),
        isFalse,
      );
    });

    test('entregue há 8 dias não é antigo', () {
      final now = DateTime.now();
      expect(
        OldPending.isOld(
          _package(
            status: PackageStatus.entregue,
            receivedAt: now.subtract(const Duration(days: 8)),
          ),
          now,
        ),
        isFalse,
      );
    });

    test('cutoff é agora menos 7 dias', () {
      final now = DateTime.now();
      expect(
        OldPending.cutoff(now)
            .difference(now.subtract(const Duration(days: 7)))
            .inSeconds,
        0,
      );
    });
  });

  // Task 7 (1.0.38+39): tocar no card Pendências navega com o
  // filtro "7+ dias" ('antigos'), não com 'recebido' — que abria
  // todas as pendentes. Falha antes da task (o toque pedia
  // 'recebido') e passa depois.
  testWidgets('tapping old-pending row navigates with 7+ days filter',
      (tester) async {
    String? requested;
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          onNavigateToTrackingWithFilter: (s) => requested = s,
        ),
      ),
    );
    // Espera o branch carregado: o card Pendências só existe nele.
    for (var i = 0;
        i < 10 && find.text('Registrar Encomenda').evaluate().isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Registrar Encomenda'), findsOneWidget);
    expect(
      find.text('1 encomenda aguardando retirada há 7+ dias'),
      findsOneWidget,
    );

    await tester.tap(
      find.text('1 encomenda aguardando retirada há 7+ dias'),
    );
    expect(requested, 'antigos');
    // Dispose tree cleanly (a tela dispara _loadData no initState).
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
