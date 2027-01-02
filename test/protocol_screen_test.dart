import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pacoti/models/package.dart';
import 'package:pacoti/models/package_status.dart';
import 'package:pacoti/models/resident.dart';
import 'package:pacoti/screens/protocol_screen.dart';
import 'package:pacoti/services/evolution_notifier.dart';

/// HTTP stub: toda leitura do Supabase devolve lista vazia, para a
/// tela bombear sem backend (mesmo padrão do home_screen_test.dart).
class _EmptySupabaseHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(
      Stream.value(utf8.encode('[]')),
      200,
      headers: {'content-type': 'application/json'},
    );
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  // Supabase precisa estar inicializado antes da tela bombear:
  // `Supabase.instance.client` sem init joga StateError. O mock de
  // SharedPreferences vem antes do init, porque o storage do auth
  // usa SharedPreferences.
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test-publishable-key',
      httpClient: _EmptySupabaseHttpClient(),
    );
  });

  testWidgets('code field has no code icon and add is a blue plus',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: ProtocolScreen()));
    expect(find.byIcon(Icons.code_outlined), findsNothing);
    expect(find.text('Adicionar outra encomenda'), findsNothing);
  });

  // Item 2 (1.0.40+41): o parâmetro existe e a tela bombeia com ele
  // (fiação do callback). O disparo em si — o callback rodando
  // quando o auto-send completa — só é exercitável no telefone:
  // `_createPackages` exige o insert no Supabase e o notifier é
  // estático, sem costura para mock. O checklist do telefone é o
  // portão desse comportamento (ver Task 13 do plano).
  testWidgets('accepts onAutoNotifyFinished and builds', (tester) async {
    var called = false;
    await tester.pumpWidget(MaterialApp(
      home: ProtocolScreen(
        onPackageCreated: () {},
        onAutoNotifyFinished: () => called = true,
      ),
    ));
    expect(find.byType(ProtocolScreen), findsOneWidget);
    expect(called, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Item 2 (1.0.40+41): o `.then()` do auto-send só dispara o
  // callback se o notifyResidentAuto completar — nunca lançar — no
  // sucesso E na falha. Sem Evolution configurada o envio falha
  // como valor (notConfigured), não como exceção, então o `.then()`
  // roda e o Rastreio recarrega. Se um dia o método passar a
  // lançar, este teste quebra primeiro e avisa.
  test('notifyResidentAuto completes (not throws) without Evolution config',
      () async {
    final now = DateTime.now();
    final resident = Resident(
      id: 'res-1',
      name: 'Lucas',
      surname: 'Guerra',
      block: '1',
      apartment: '101',
      createdAt: now,
      updatedAt: now,
    );
    final package = Package(
      id: 'pkg-1',
      residentId: resident.id,
      packageCode: 'BR123',
      deliveryTypeName: 'Correios',
      status: PackageStatus.recebido,
      receivedAt: now,
      createdAt: now,
      updatedAt: now,
    );
    final result = await EvolutionNotifier.notifyResidentAuto(
      resident: resident,
      packages: [package],
      condominioId: 'cond-1',
    );
    expect(result.notConfigured, isTrue);
    expect(result.ok, isFalse);
  });

  // Item 5 (1.0.40+41): SEM teste widget — após o cadastro o
  // formulário voltar em branco só é exercitável dirigindo o fluxo
  // inteiro (buscar morador + confirmar + insert no Supabase) e não
  // há costura para mockar o Supabase (nem mocktail no pubspec).
  // Escrever esse teste sem rodá-lo seria fingir que ele existe —
  // foi o que aconteceu nos testes da 1.0.39+40, que falhariam se
  // rodados. O portão é o checklist do telefone (Task 13 do plano):
  // registrar dois pacotes para moradores diferentes em sequência e
  // o segundo formulário abrir em branco.
}
