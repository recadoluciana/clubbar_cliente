import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/carrinho/carrinho_screen.dart';
import 'package:clubbar_cliente/screens/main/main_navigation_screen.dart';
import 'package:clubbar_cliente/services/cart_badge_notifier.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/utils/value_formatters.dart';
import 'package:clubbar_cliente/widgets/clubbar_app_bar.dart';
import 'package:clubbar_cliente/widgets/clubbar_navigation_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('carrinho interno usa a barra da navegação principal', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final canais = tester.binding.defaultBinaryMessenger;
    canais.setMockMethodCallHandler(canal, (_) async => null);
    addTearDown(() => canais.setMockMethodCallHandler(canal, null));
    MainNavigationController.irParaHome();
    addTearDown(MainNavigationController.irParaHome);
    final cliente = MockClient((_) async => http.Response('[]', 200));

    await http.runWithClient(() async {
      MainNavigationController.abrirTela(
        CarrinhoScreen(
          loja: Loja.fromJson({
            'loja_id': 2,
            'organizacao_id': 1,
            'nmloja': 'Copo a Copo',
          }),
          abertaNaNavegacaoPrincipal: true,
        ),
      );
      await tester.pumpWidget(const MaterialApp(home: MainNavigationScreen()));
      await tester.pumpAndSettle();
      final barra = find.byType(ClubbarNavigationBar);
      expect(barra, findsOneWidget);
      expect(find.text('Login').hitTestable(), findsOneWidget);
      final icone = find.descendant(
        of: find.byType(ClubbarAppBar),
        matching: find.byIcon(Icons.person_rounded),
      );
      expect(tester.widget<Icon>(icone).color, Colors.amber);
      await tester.tap(find.descendant(of: barra, matching: find.text('Home')));
      await tester.pump();
      expect(MainNavigationController.telaInterna.value, isNull);
      expect(find.byType(CarrinhoScreen), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => cliente);
  });

  for (final (nome, falhaParcial, carrinhoInterno) in [
    (
      'um toque remove todas as unidades do produto e seus brindes',
      false,
      false,
    ),
    ('remoção direta atualiza o carrinho após uma falha parcial', true, false),
    ('aviso de remoção fica acima dos botões do carrinho interno', false, true),
  ]) {
    testWidgets(
      nome,
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 700);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        SharedPreferences.setMockInitialValues({
          'cliente_id': 4,
          'nmcliente': 'Mariana Compradora',
        });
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
          final carrinho = CarrinhoScreen(
            loja: Loja.fromJson({
              'loja_id': 2,
              'organizacao_id': 1,
              'nmloja': 'Teste',
            }),
            abertaNaNavegacaoPrincipal: carrinhoInterno,
          );
          if (carrinhoInterno) {
            MainNavigationController.irParaHome();
            addTearDown(MainNavigationController.irParaHome);
            MainNavigationController.abrirTela(carrinho);
          }
          await tester.pumpWidget(
            MaterialApp(
              home: carrinhoInterno ? const MainNavigationScreen() : carrinho,
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Cerveja'), findsOneWidget);
          expect(find.text('Água'), findsOneWidget);
          final topbar = find.byType(ClubbarAppBar);
          final loja = find.descendant(
            of: topbar,
            matching: find.text('Teste'),
          );
          final sessao = find.descendant(
            of: topbar,
            matching: find.text('Mariana'),
          );
          final icone = find.descendant(
            of: topbar,
            matching: find.byIcon(Icons.person_rounded),
          );
          final titulo = find.text('Minha compra');
          final quantidadeProdutos = find.text('3 produtos');
          final total = find.text(ValueFormatters.moeda(25));
          final continuar = find.text('Continuar escolhendo produtos');
          final barra = find.byType(ClubbarNavigationBar);

          expect(loja, findsOneWidget);
          expect(sessao.hitTestable(), findsOneWidget);
          expect(tester.widget<Icon>(icone).color, Colors.amber);
          expect(
            tester.getTopLeft(loja).dx,
            lessThan(tester.getTopLeft(sessao).dx),
          );
          expect(
            find.descendant(
              of: topbar,
              matching: find.byIcon(Icons.receipt_long_outlined),
            ),
            findsNothing,
          );
          expect(
            tester.getTopLeft(titulo).dy,
            greaterThan(tester.getTopLeft(loja).dy),
          );
          expect(
            tester.widget<Text>(titulo).style?.color,
            Colors.blue.shade700,
          );
          expect(quantidadeProdutos, findsOneWidget);
          expect(tester.getTopRight(total).dx, closeTo(374, 1));
          expect(tester.widget<Text>(total).style?.fontWeight, FontWeight.w800);
          expect(tester.widget<Text>(total).style?.fontSize, 22);
          expect(tester.widget<Text>(continuar).style?.fontSize, 16);
          expect(barra, findsOneWidget);
          expect(
            tester.getTopLeft(barra).dy,
            greaterThan(tester.getBottomLeft(continuar).dy),
          );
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
          expect(find.text('1 produto'), findsOneWidget);

          final aviso = find.byType(SnackBar);
          final voltarAoCardapio = find.widgetWithText(
            TextButton,
            'Continuar escolhendo produtos',
          );
          final pagar = find.widgetWithText(
            ElevatedButton,
            'Escolher forma de pagamento',
          );
          expect(find.text('"Cerveja" removido da compra.'), findsOneWidget);
          expect(
            tester.widget<SnackBar>(aviso).duration,
            const Duration(seconds: 2),
          );
          expect(
            tester.getBottomLeft(aviso).dy,
            lessThanOrEqualTo(tester.getTopLeft(voltarAoCardapio).dy),
          );
          expect(pagar.hitTestable(), findsOneWidget);
          expect(tester.widget<ElevatedButton>(pagar).onPressed, isNotNull);
          await tester.pump(const Duration(seconds: 2));
          await tester.pumpAndSettle();
          expect(aviso, findsNothing);
          await tester.pumpWidget(const SizedBox.shrink());
        }, () => client);
      },
    );
  }
}
