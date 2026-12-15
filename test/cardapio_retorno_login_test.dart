import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/login/login_screen.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final cancelar in [false, true]) {
    testWidgets('cardápio após ${cancelar ? 'cancelar' : 'concluir'} o login', (tester) async {
      tester.view.physicalSize = const Size(600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final consultas = <String?>[];
      var resgates = 0;
      final client = MockClient((request) async {
        Object resposta = {};
        if (request.url.path.endsWith('/cardapio-publicado')) {
          resposta = {'categorias': [
            {'categoria_id': 1, 'nmcategoria': 'Bebidas', 'itens': [
              {'produto_id': 1, 'cardapioitem_id': 1, 'categoria_id': 1,
               'nmproduto': 'Cortesia do Niver', 'sitproduto': 'ATIVO', 'vrprecoprod': 10}
            ]}
          ]};
        } else if (request.url.path.endsWith('/ofertas')) {
          consultas.add(request.url.queryParameters['cliente_id']);
          resposta = [{'produto_id': 1, 'tipo': 'CORTESIA', 'campanha_id': 9,
            'disponivel_para_cliente': true}];
        } else if (request.url.path == '/auth/login') {
          resposta = {'access_token': 'token', 'cliente_id': 2, 'nmcliente': 'Cliente'};
        } else if (request.url.path.contains('/resgatar')) {
          resgates++;
        } else if (request.url.path == '/entregas/pendentes') {
          resposta = [];
        } else if (request.url.path == '/carrinho/itens') {
          resposta = {'itens': []};
        }
        return http.Response(jsonEncode(resposta), 200, headers: {'content-type': 'application/json'});
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: ProdutosLojaScreen(
          loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Niver Tia Lu'}),
        ))));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cortesia do Niver'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Resgatar cortesia').first);
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
        if (cancelar) {
          await tester.tap(find.byIcon(Icons.arrow_back).first);
        } else {
          await tester.ensureVisible(find.text('Entrar com e-mail'));
          await tester.tap(find.text('Entrar com e-mail'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Já tenho cadastro'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField).at(0), 'cliente@example.com');
          await tester.enterText(find.byType(TextField).at(1), 'senha123');
          await tester.ensureVisible(find.text('Entrar'));
          await tester.tap(find.text('Entrar'));
        }
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsNothing);
        expect(find.text('Cortesia do Niver'), findsOneWidget);
        expect(resgates, 0);
        if (!cancelar) {
          expect(consultas, contains('2'));
          await tester.tap(find.text('Resgatar cortesia').first);
          await tester.pumpAndSettle();
          expect(find.text('Confirma o resgate da cortesia Cortesia do Niver?'), findsOneWidget);
          expect(resgates, 0);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }, () => client);
    });
  }
}
