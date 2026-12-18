import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/carrinho/carrinho_screen.dart';
import 'package:clubbar_cliente/services/cart_badge_notifier.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final falhaParcial in [false, true]) {
    testWidgets(
      falhaParcial
          ? 'remoção direta atualiza o carrinho após uma falha parcial'
          : 'um toque remove todas as unidades do produto e seus brindes',
      (tester) async {
        SharedPreferences.setMockInitialValues({'cliente_id': 4});
        const canal = MethodChannel(
          'plugins.it_nomads.com/flutter_secure_storage',
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          canal,
          (_) async => 'token',
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            canal,
            null,
          ),
        );
        var quantidade = 2;
        var falharNaSegundaUnidade = falhaParcial;
        CartBadgeNotifier.limpar();
        addTearDown(CartBadgeNotifier.limpar);
        final requests = <http.Request>[];
        final client = MockClient((request) async {
          requests.add(request);
          Object body = <String, dynamic>{};
          if (request.method == 'DELETE') {
            if (falharNaSegundaUnidade && quantidade == 1) {
              falharNaSegundaUnidade = false;
              return http.Response(
                '{"detail":"Não foi possível remover a segunda unidade."}',
                503,
                headers: {'content-type': 'application/json'},
              );
            }
            quantidade--;
          }
          if (request.url.path.endsWith('/carrinho/itens')) {
            body = {
              'carrinho_id': 5,
              'itens': [
                for (var i = 0; i < quantidade; i++)
                  {
                    'itcarrinho_id': 7 + i,
                    'produto_id': 3,
                    'cardapioitem_id': 10,
                    'campanha_id': 4,
                    'tipo_campanha': 'COMPRE_GANHE',
                    'produto_brinde_id': 8,
                    'nmproduto_brinde': 'Chaveiro',
                    'nmproduto': 'Cerveja',
                    'qt': 1,
                    'vrprecoprod': 10,
                    'vrprecofinal': 10,
                  },
                {
                  'itcarrinho_id': 12,
                  'produto_id': 9,
                  'nmproduto': 'Água',
                  'qt': 1,
                  'vrprecoprod': 5,
                  'vrprecofinal': 5,
                },
              ],
            };
          }
          if (request.url.path.endsWith('/qtde_itens_geral')) {
            body = {'qt_total': quantidade + 1};
          }
          return http.Response(
            jsonEncode(body),
            200,
            headers: {'content-type': 'application/json'},
          );
        });
        await http.runWithClient(() async {
          await tester.pumpWidget(
            MaterialApp(
              home: CarrinhoScreen(
                loja: Loja.fromJson({
                  'loja_id': 2,
                  'organizacao_id': 1,
                  'nmloja': 'Teste',
                }),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Cerveja'), findsOneWidget);
          expect(find.text('Água'), findsOneWidget);
          expect(find.text('Minha compra - Teste'), findsOneWidget);
          expect(find.text('Continuar escolhendo produtos'), findsOneWidget);
          expect(find.text('Escolher forma de pagamento'), findsOneWidget);
          expect(find.text('+ Chaveiro de brinde'), findsOneWidget);
          await tester.tap(find.byTooltip('Remover item').first);
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
          final removidos = requests
              .where((r) => r.method == 'DELETE')
              .toList();
          expect(removidos, hasLength(2));
          for (final removido in removidos) {
            expect(removido.url.path, endsWith('/carrinho/5/produto/3/um'));
            expect(removido.url.queryParameters['campanha_id'], '4');
            expect(removido.url.queryParameters['produto_brinde_id'], '8');
          }

          if (falhaParcial) {
            expect(quantidade, 1);
            expect(CartBadgeNotifier.totalItens.value, 2);
            expect(find.text('+ Chaveiro de brinde'), findsOneWidget);
            await tester.tap(find.byTooltip('Remover item').first);
            await tester.pumpAndSettle();
            expect(requests.where((r) => r.method == 'DELETE'), hasLength(3));
          }

          expect(quantidade, 0);
          expect(CartBadgeNotifier.totalItens.value, 1);
          expect(find.text('Cerveja'), findsNothing);
          expect(find.text('+ Chaveiro de brinde'), findsNothing);
          expect(find.text('Água'), findsOneWidget);
        }, () => client);
      },
    );
  }
}
