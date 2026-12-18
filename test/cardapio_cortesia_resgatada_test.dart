import 'dart:convert';

import 'package:clubbar_cliente/models/loja.dart';
import 'package:clubbar_cliente/screens/produtos_loja/produtos_loja_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:clubbar_cliente/utils/value_formatters.dart';
import 'package:clubbar_cliente/widgets/confetes_celebracao.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final (restantes, disponivel) in [(0, false), (1, true), (10, false), (10, true), (null, true)]) {
    testWidgets('cortesia nas ofertas: $restantes restantes, disponível $disponivel', (tester) async {
      tester.view.physicalSize = const Size(390, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'cliente_id': 2});
      const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
      final requisicoes = <String>[];
      final client = MockClient((request) async {
        final path = request.url.path;
        requisicoes.add(path);
        Object data = <String, dynamic>{};
        if (path.endsWith('/cardapio-publicado')) {
          data = {'vendas_habilitadas': true, 'validade_padrao_fichas_dias': 0, 'categorias': [
            {'categoria_id': 1, 'nmcategoria': 'Bebidas sem álcool', 'itens': [
              {'produto_id': 10, 'cardapioitem_id': 11, 'categoria_id': 1,
                'loja_id': 8, 'organizacao_id': 6, 'nmproduto': 'Chá gelado',
                'dsproduto': 'Bebida refrescante', 'sitproduto': 'ATIVO', 'vrprecoprod': 3.0}
            ]}
          ]};
        } else if (path.endsWith('/ofertas')) {
          data = [{'produto_id': 10, 'tipo': 'CORTESIA', 'campanha_id': 42,
            'disponivel_para_cliente': disponivel, 'restantes': restantes,
            'validade_ticket_dias': 7, 'mostrar_fim_cardapio': true,
            'dthrfim': '2027-01-07T12:00:00'}];
        } else if (path == '/entregas/pendentes') {
          data = [];
        } else if (path == '/carrinho/itens') {
          data = {'itens': []};
        } else if (path == '/carrinho/qtde_itens_geral') {
          data = {'qt_total': 0};
        }
        return http.Response(jsonEncode(data), 200, headers: {'content-type': 'application/json'});
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(home: ProdutosLojaScreen(
          loja: Loja.fromJson({'loja_id': 8, 'organizacao_id': 6, 'nmloja': 'Copo a Copo'}),
        )));
        await tester.pumpAndSettle();
        if (restantes == 0) {
          expect(find.text('Promoções/Cortesias'), findsNothing);
          expect(find.text('Resgatar cortesia'), findsNothing);
          return;
        }
        expect(find.text('Promoções/Cortesias'), findsOneWidget);
        expect(find.text('Cortesia'), findsNothing);
        await tester.tap(find.text('Chá gelado'));
        await tester.pumpAndSettle();
        expect(find.text('Chá gelado'), findsOneWidget);
        expect(find.text('Você já resgatou esta cortesia.'), disponivel ? findsNothing : findsOneWidget);
        expect(find.text('Cortesia'), findsOneWidget);
        expect(find.text('Você terá 30 dias após o resgate para consumir.'), findsNothing);
        expect(find.text('QR Code válido por 7 dias\napós o resgate'), findsOneWidget);
        final textoBotao = 'Resgatar cortesia';
        expect(find.text(textoBotao), findsOneWidget);
        final validade = find.textContaining('Promoção válida até 07/01/2027, 12:00');
        expect(validade, findsOneWidget);
        await tester.ensureVisible(validade);
        await tester.pumpAndSettle();
        expect(tester.getBottomRight(validade).dy,
            lessThanOrEqualTo(tester.getTopLeft(find.text('Minha compra')).dy));
        expect(find.text('Cortesias disponíveis'), findsNothing);
        expect(find.textContaining('cortesias restantes'), findsNothing);
        expect(find.textContaining('restantes'), findsNothing);
        expect(find.textContaining('1 restante'), findsNothing);
        expect(find.text('Cortesia R\$ 0,00'), findsNothing);
        final precoOriginal = find.text('${ValueFormatters.moeda(3)} por unidade');
        expect(precoOriginal, findsOneWidget);
        expect(tester.widget<Text>(precoOriginal).style!.decoration, TextDecoration.lineThrough);
        expect(tester.getTopLeft(find.text('Cortesia')).dy,
            greaterThan(tester.getTopLeft(precoOriginal).dy));
        expect(find.widgetWithText(ElevatedButton, 'Comprar'), findsNothing);
        expect(find.byTooltip('Aumentar quantidade'), findsNothing);
        expect(find.byTooltip('Diminuir quantidade'), findsNothing);
        if (!disponivel) {
          expect(tester.widget<Text>(find.text('Você já resgatou esta cortesia.')).style!.color,
              Colors.red.shade700);
        }
        final botao = find.widgetWithText(ElevatedButton, textoBotao);
        final resgate = tester.widget<ElevatedButton>(botao);
        expect(resgate.onPressed, disponivel ? isNotNull : isNull);
        expect(resgate.style!.backgroundColor!.resolve(disponivel ? {} : {WidgetState.disabled}),
            disponivel ? Colors.green.shade700 : Colors.grey.shade300);
        expect(tester.widget<Text>(find.text('Cortesia')).style!.color, Colors.green.shade700);
        if (disponivel) {
          await tester.ensureVisible(botao);
          await tester.pumpAndSettle();
          await tester.tap(botao);
          await tester.pumpAndSettle();
          final cancelar = tester.widget<TextButton>(find.widgetWithText(TextButton, 'Cancelar'));
          final confirmar = tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Resgatar'));
          expect(cancelar.style!.foregroundColor!.resolve({}), Colors.red);
          expect(confirmar.style!.backgroundColor!.resolve({}), Colors.green.shade700);
          await tester.tap(find.widgetWithText(TextButton, 'Cancelar'));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.text('Bebidas sem álcool'));
        await tester.tap(find.text('Bebidas sem álcool'));
        await tester.pumpAndSettle();
        expect(find.text('Chá gelado'), findsOneWidget);
        expect(botao, findsNothing);
        expect(find.text('Cortesia'), findsNothing);
        expect(find.widgetWithText(ElevatedButton, 'Comprar'), findsOneWidget);
        expect(requisicoes.where((path) => path.endsWith('/resgatar')), isEmpty);
        if (disponivel && restantes == null) {
          await tester.ensureVisible(find.text('Promoções/Cortesias'));
          await tester.tap(find.text('Promoções/Cortesias'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Chá gelado'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(botao);
          await tester.pumpAndSettle();
          await tester.tap(botao);
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(ElevatedButton, 'Resgatar'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.text('Ver item comprado na sua carteira'), findsOneWidget);
          expect(find.byType(ConfetesCelebracao), findsOneWidget);
          expect(find.text('Voltar ao cardápio'), findsNothing);
          await tester.tap(find.text('Ver item comprado na sua carteira'));
          expect(MainNavigationController.abaIndex.value, 2);
          await tester.pumpWidget(const SizedBox.shrink());
          MainNavigationController.irParaHome();
        }
        expect(tester.takeException(), isNull);
      }, () => client);
    });
  }
}
