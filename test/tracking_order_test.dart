import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pacoti/models/resident.dart';
import 'package:pacoti/screens/tracking_screen.dart';

/// Item 1 (1.0.40+41): os grupos de pendentes do Rastreio passam a
/// ser ordenados por bloco → apartamento → nome do morador, e as
/// entregues continuam data DESC.
///
/// TDD: este teste foi escrito antes da implementação. Sem Flutter
/// SDK aqui e sem `flutter test` no CI, ele foi validado LENDO o
/// código contra a API real do Flutter/Supabase — NÃO foi executado.
/// O portão real é o checklist no telefone (Task 13 do lote).

Resident _resident({
  required String block,
  required String apartment,
  String name = 'Ana',
  String surname = 'Silva',
}) {
  return Resident(
    id: 'res-$block-$apartment-$name-$surname',
    name: name,
    surname: surname,
    block: block,
    apartment: apartment,
    createdAt: DateTime(2027, 1, 1),
    updatedAt: DateTime(2027, 1, 1),
  );
}

void main() {
  group('compareBlockAptName', () {
    test('"19" depois de "2" (número, não string)', () {
      final residents = [
        _resident(block: '19', apartment: '101'),
        _resident(block: '2', apartment: '101'),
        _resident(block: '10', apartment: '101'),
      ]..sort(compareBlockAptName);
      expect(residents.map((r) => r.block).toList(), ['2', '10', '19']);
    });

    test('"1A" junto do "1" e antes do "2"', () {
      final residents = [
        _resident(block: '2', apartment: '101'),
        _resident(block: '1A', apartment: '101'),
        _resident(block: '1', apartment: '101'),
      ]..sort(compareBlockAptName);
      expect(residents.map((r) => r.block).toList(), ['1', '1A', '2']);
    });

    test('"Torre A" cai para lexicográfico, depois dos numerados', () {
      final residents = [
        _resident(block: 'Torre A', apartment: '1'),
        _resident(block: '19', apartment: '101'),
        _resident(block: '2', apartment: '101'),
      ]..sort(compareBlockAptName);
      expect(
        residents.map((r) => r.block).toList(),
        ['2', '19', 'Torre A'],
      );
    });

    test('apartamento numérico: "20" antes de "101"', () {
      final residents = [
        _resident(block: '2', apartment: '101'),
        _resident(block: '2', apartment: '20'),
        _resident(block: '2', apartment: '3'),
      ]..sort(compareBlockAptName);
      expect(
        residents.map((r) => r.apartment).toList(),
        ['3', '20', '101'],
      );
    });

    test('desempate por nome no mesmo bloco e apartamento', () {
      final residents = [
        _resident(
          block: '2',
          apartment: '101',
          name: 'Carlos',
          surname: 'Souza',
        ),
        _resident(
          block: '2',
          apartment: '101',
          name: 'Ana',
          surname: 'Souza',
        ),
        _resident(
          block: '2',
          apartment: '101',
          name: 'Bruno',
          surname: 'Souza',
        ),
      ]..sort(compareBlockAptName);
      expect(
        residents.map((r) => r.fullName).toList(),
        ['Ana Souza', 'Bruno Souza', 'Carlos Souza'],
      );
    });
  });

  group('leadingNumber', () {
    test('extrai o primeiro número; null sem dígito', () {
      expect(leadingNumber('19'), 19);
      expect(leadingNumber('1A'), 1);
      expect(leadingNumber('Bloco 4'), 4);
      expect(leadingNumber('Torre A'), isNull);
      expect(leadingNumber(''), isNull);
    });
  });

  group('ordem dos grupos no Rastreio (widget)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    setUpAll(() async {
      SharedPreferences.setMockInitialValues({});
      await Supabase.initialize(
        url: 'https://test.supabase.co',
        publishableKey: 'test-publishable-key',
        httpClient: _StubHttpClient(),
      );
    });

    testWidgets('pendentes em bloco → apto → nome; entregues data DESC',
        (tester) async {
      // Viewport alto: todos os cards cabem sem rolar (o ListView
      // só constrói o que está visível — sem altura, os últimos
      // itens não existiriam na árvore para medir o dy).
      tester.view.physicalSize = const Size(360, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: TrackingScreen()));
      // _loadPackages é assíncrono (PostgREST via stub) e os cards
      // entram com StaggerIn (até 10dp de deslocamento) — só medir
      // depois de tudo assentado.
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      double dy(String text) => tester.getTopLeft(find.text(text)).dy;

      // Pendentes: bloco 1A < bloco 2 apto 20 < bloco 2 apto 101 <
      // bloco 19 < Torre A. O grupo do bloco 19 é o ÚNICO não
      // avisado — na ordem antiga ele viria primeiro; na nova, o
      // bloco manda.
      expect(dy('Carlos Almeida'), lessThan(dy('Bruno Barbosa')));
      expect(dy('Bruno Barbosa'), lessThan(dy('Ana Alves')));
      expect(dy('Ana Alves'), lessThan(dy('Zé Zulmira')));
      expect(dy('Zé Zulmira'), lessThan(dy('Diana Duarte')));

      // Entregues (cards individuais, identificados pelo código):
      // data de baixa DESC — a mais recente primeiro.
      expect(dy('ENT-RECENTE'), lessThan(dy('ENT-ANTIGA')));

      // Todos os pendentes antes de qualquer entregue.
      expect(dy('Diana Duarte'), lessThan(dy('ENT-RECENTE')));
    });
  });
}

/// Stub: responde às rotas do Supabase. `protocolos` devolve as
/// encomendas fixas do teste (com o `morador` embutido, como o
/// `packageSelect` do app); o resto devolve `[]`. Sem usuário
/// logado, o `ensureCurrentCondominiumId` retorna null antes de
/// qualquer chamada e o resumo da RPC vira `{}` (matriz vazia) —
/// a lista volta como está e os chips contam 0 (só cosmético aqui).
class _StubHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = request.url.pathSegments.contains('protocolos')
        ? jsonEncode(_packagesJson)
        : '[]';
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      headers: {'content-type': 'application/json'},
    );
  }
}

Map<String, dynamic> _packageJson({
  required String id,
  required String residentId,
  required String code,
  required String status,
  required String receivedAt,
  String? deliveredAt,
  String? lastNotifiedAt,
  required String residentName,
  required String residentSurname,
  required String block,
  required String apartment,
}) {
  return {
    'id': id,
    'morador_id': residentId,
    'codigo_encomenda': code,
    'status': status,
    'data_recebimento': receivedAt,
    'data_entrega': deliveredAt,
    'last_notified_at': lastNotifiedAt,
    'created_at': receivedAt,
    'updated_at': receivedAt,
    'morador': {
      'id': residentId,
      'nome': residentName,
      'sobrenome': residentSurname,
      'bloco': block,
      'apartamento': apartment,
      'created_at': receivedAt,
      'updated_at': receivedAt,
    },
  };
}

/// Ordem de chegada propositalmente embaralhada: o sort do build é
/// que tem que ordenar — o teste falha se a lista vier na ordem do
/// servidor.
final List<Map<String, dynamic>> _packagesJson = [
  _packageJson(
    id: 'pkg-ze',
    residentId: 'res-ze',
    code: 'PEN-ZE',
    status: 'recebido',
    receivedAt: '2027-01-01T09:00:00Z',
    lastNotifiedAt: null, // único não avisado — na ordem antiga, primeiro
    residentName: 'Zé',
    residentSurname: 'Zulmira',
    block: '19',
    apartment: '101',
  ),
  _packageJson(
    id: 'pkg-ent-antiga',
    residentId: 'res-sara',
    code: 'ENT-ANTIGA',
    status: 'entregue',
    receivedAt: '2026-12-29T09:00:00Z',
    deliveredAt: '2026-12-30T10:00:00Z',
    lastNotifiedAt: '2026-12-29T10:00:00Z',
    residentName: 'Sara',
    residentSurname: 'Antiga',
    block: '3',
    apartment: '301',
  ),
  _packageJson(
    id: 'pkg-ana',
    residentId: 'res-ana',
    code: 'PEN-ANA',
    status: 'recebido',
    receivedAt: '2027-01-01T09:00:00Z',
    lastNotifiedAt: '2027-01-01T11:00:00Z',
    residentName: 'Ana',
    residentSurname: 'Alves',
    block: '2',
    apartment: '101',
  ),
  _packageJson(
    id: 'pkg-ent-recente',
    residentId: 'res-rui',
    code: 'ENT-RECENTE',
    status: 'entregue',
    receivedAt: '2027-01-01T09:00:00Z',
    deliveredAt: '2027-01-02T10:00:00Z',
    lastNotifiedAt: '2027-01-01T10:00:00Z',
    residentName: 'Rui',
    residentSurname: 'Recente',
    block: '3',
    apartment: '302',
  ),
  _packageJson(
    id: 'pkg-diana',
    residentId: 'res-diana',
    code: 'PEN-DIA',
    status: 'recebido',
    receivedAt: '2027-01-01T09:00:00Z',
    lastNotifiedAt: '2027-01-01T11:00:00Z',
    residentName: 'Diana',
    residentSurname: 'Duarte',
    block: 'Torre A',
    apartment: '1',
  ),
  _packageJson(
    id: 'pkg-bruno',
    residentId: 'res-bruno',
    code: 'PEN-BRU',
    status: 'recebido',
    receivedAt: '2027-01-01T09:00:00Z',
    lastNotifiedAt: '2027-01-01T11:00:00Z',
    residentName: 'Bruno',
    residentSurname: 'Barbosa',
    block: '2',
    apartment: '20',
  ),
  _packageJson(
    id: 'pkg-carlos',
    residentId: 'res-carlos',
    code: 'PEN-CAR',
    status: 'recebido',
    receivedAt: '2027-01-01T09:00:00Z',
    lastNotifiedAt: '2027-01-01T11:00:00Z',
    residentName: 'Carlos',
    residentSurname: 'Almeida',
    block: '1A',
    apartment: '5',
  ),
];
