import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/detalhe_evento/detalhe_evento_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final caso in ['cortesia', 'pago', 'varias', 'expirada', 'resgatada', 'falha']) {
    testWidgets('modalidade única: $caso', (tester) async {
      await initializeDateFormatting('pt_BR');
      tester.view.physicalSize = const Size(375, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'cliente_id': 1, 'access_token': 'token'});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'), (_) async => 'token');
      final pago = caso == 'pago' || caso == 'varias';
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        if (path.endsWith('/cortesia/status') && caso == 'expirada') {
          return http.Response('{}', 401);
        }
        if (path.endsWith('/cortesia/status') && caso == 'falha') {
          return http.Response('{}', 503);
        }
        final Object body = path == '/eventos/10'
          ? {'evento_id': 10, 'nmtituloevento': 'Festival', 'nmloja': 'Casa', 'dtinicioevento': '2099-12-13T13:00:00', 'statusevento': 'ATIVO'}
          : path == '/eventos/10/lotes'
            ? [{'lote_id': 1, 'loteglobal_id': 1, 'evento_id': 10, 'nmlote': 'Lote 1', 'nmsetor': 'Pista', 'qttotallote': 50,
                'precos': [{'lotepreco_id': 1, 'nmpreco': 'Inteira', 'tipopreco': pago ? 'INTEIRA' : 'CORTESIA', 'vrpreco': pago ? 10 : 0},
                  if (caso == 'varias') {'lotepreco_id': 2, 'nmpreco': 'Meia', 'tipopreco': 'MEIA', 'vrpreco': 5}]}]
            : path.endsWith('/cortesia/status') ? {'resgatada': caso == 'resgatada'}
            : path == '/clientes/me' ? {'nmcliente': 'Pessoa Teste', 'nrcpfcliente': '12345678909'}
            : path == '/reservas-ingressos/resgate-cortesia' ? {'gratuito': true, 'venda_id': 40}
            : path == '/reservas-ingressos/grupo' ? {'compra_evento_id': 20, 'cliente_id': 1, 'quantidade': 1,
                'segundos_restantes': 900, 'valor_total': 10, 'status': 'PREENCHENDO', 'itens': [
                  {'reserva_ingresso_id': 30, 'lotepreco_id': 1, 'quantidade': 1, 'nome_modalidade': 'Inteira',
                   'nome_setor': 'Pista', 'valor_unitario': 10, 'valor_total': 10}]}
            : [];
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(home: DetalheEventoScreen(eventoId: 10,
          loja: Loja.fromJson({'loja_id': 5, 'organizacao_id': 1, 'nmloja': 'Casa'}))));
        await tester.pumpAndSettle();
        final botao = find.text(pago ? 'Comprar ingresso' : 'Resgatar cortesia');
        await tester.ensureVisible(botao);
        await tester.tap(botao);
        await tester.pumpAndSettle();
        expect(find.text('Selecione um setor'), findsNothing);
        if (caso == 'varias') {
          expect(find.text('Inteira'), findsOneWidget);
          expect(find.text('Meia'), findsOneWidget);
          expect(find.text('Quantidade'), findsNothing);
        } else if (pago) {
          expect(find.text('Quantidade'), findsOneWidget);
          expect(find.textContaining('Ingresso: R\$'), findsOneWidget);
          expect(find.text('Continuar'), findsOneWidget);
          await tester.tap(find.text('Continuar'));
          await tester.pumpAndSettle();
          final reservas = requests.where((r) => r.url.path == '/reservas-ingressos/grupo').toList();
          expect(reservas, hasLength(1));
          final itens = (jsonDecode(reservas.single.body) as Map)['itens'] as List;
          expect(itens.single['quantidade'], 1);
          expect(find.text('Conferir ingressos'), findsOneWidget);
        } else if (caso == 'cortesia') {
          expect(find.text('Nome: Pessoa Teste'), findsOneWidget);
          expect(find.text('CPF: 123.456.789-09'), findsOneWidget);
          expect(find.text('Resgatar'), findsNothing);
          await tester.tap(find.widgetWithText(FilledButton, 'Resgatar cortesia'));
          await tester.pumpAndSettle();
          expect(requests.where((r) => r.url.path == '/reservas-ingressos/resgate-cortesia'), hasLength(1));
        } else if (caso == 'expirada') {
          expect(find.text('Sua sessão expirou. Entre novamente para resgatar a cortesia.'), findsOneWidget);
          expect(find.text('Entrar novamente'), findsOneWidget);
        } else if (caso == 'resgatada') {
          expect(find.text('Você já resgatou esta cortesia.'), findsOneWidget);
        } else {
          expect(find.text('Não foi possível verificar a cortesia. Tente novamente.'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }
}
