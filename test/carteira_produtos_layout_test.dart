import 'package:clubbar_cliente/screens/carteira/carteira_loja_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  testWidgets('pedido de entrega mostra detalhes e QR quando está em rota', (tester) async {
    await initializeDateFormatting('pt_BR');
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tela = GlobalKey<CarteiraLojaScreenState>();
    final item = <String, dynamic>{
      'itvenda_id': 7, 'nmproduto': 'Xeque Mate',
      'dsproduto': 'Bebida gelada', 'nmcliente': 'Luciana',
      'dtpedidoentrega': '2026-12-07T20:15:00-03:00',
      'dtcriacao': '2026-12-07T19:00:00-03:00',
      'tipo_operacao': 'DELIVERY', 'situacaoentrega': 'EM_ROTA',
      'situacaovenda': 'PAGA', 'qrcodeentrega': 'pedido-token',
    };
    await tester.pumpWidget(MaterialApp(home: CarteiraLojaScreen(
      key: tela, nomeLoja: 'Loja', logoLoja: '', nomeCliente: 'Cliente',
      itens: [item], onAtualizar: null, onVoltar: () {},
    )));
    tela.currentState!.abrirQr(item);
    await tester.pumpAndSettle();
    expect(find.text('Meu Pedido'), findsOneWidget);
    expect(find.descendant(of: find.byType(Dialog), matching: find.text('Xeque Mate')), findsOneWidget);
    expect(find.text('Bebida gelada'), findsOneWidget);
    expect(find.text('Cliente: Luciana'), findsOneWidget);
    expect(find.text('Pedido em: 07/12/2026 às 20h15'), findsOneWidget);
    expect(tester.widget<QrImageView>(find.byType(QrImageView)).key, const ValueKey('CLUBBAR-PRODUTO:pedido-token'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('agrupa produtos e usa o QR da unidade escolhida', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final itens = [
      {
        'itvenda_id': 1,
        'produto_id': 5,
        'nmproduto': 'Cerveja',
        'qtitvenda': 1,
        'vrunititvenda': 3,
        'qrtokenitvenda': 'primeiro',
        'dtexpiraitvenda_fmt': '20/12/2099',
      },
      {
        'itvenda_id': 2,
        'produto_id': 5,
        'nmproduto': 'Cerveja',
        'qtitvenda': 1,
        'vrunititvenda': 3,
        'qrtokenitvenda': 'segundo',
        'urlfotoproduto': 'https://example.com/cerveja.png',
        'dtexpiraitvenda_fmt': '10/12/2099',
      },
      {
        'itvenda_id': 3,
        'produto_id': 5,
        'nmproduto': 'Cerveja',
        'qtitvenda': 1,
        'vrunititvenda': 0,
        'qrtokenitvenda': 'cortesia',
        'dtexpiraitvenda_fmt': '30/12/2099',
      },
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: CarteiraLojaScreen(
          nomeLoja: 'Loja',
          logoLoja: '',
          nomeCliente: 'Cliente',
          itens: itens,
          onAtualizar: () async => [itens.first],
          onVoltar: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Cerveja'), findsOneWidget);
    expect(find.text('3 unidades disponíveis'), findsOneWidget);
    expect(find.text('1 cortesia'), findsOneWidget);
    expect(find.text('Próxima validade: 10/12/2099'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Próxima validade: 10/12/2099')).style?.color,
      const Color(0xFFC62828),
    );
    await tester.tap(find.text('Presentear'));
    await tester.pumpAndSettle();
    expect(find.text('Escolha uma unidade para presentear'), findsOneWidget);
    await tester.tap(find.text('Unidade 2'));
    await tester.pumpAndSettle();
    expect(find.text('Enviar como presente'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('QR Code'));
    await tester.pumpAndSettle();
    expect(find.text('Unidade 1'), findsOneWidget);
    expect(find.text('Unidade 2'), findsOneWidget);
    expect(find.text('Unidade 3'), findsOneWidget);
    expect(find.text('Válida até 30/12/2099 • Cortesia'), findsOneWidget);
    await tester.tap(find.text('Unidade 1'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<QrImageView>(find.byType(QrImageView)).key,
      const ValueKey('CLUBBAR-PRODUTO:segundo'),
    );
    final foto = find.byKey(const ValueKey('foto-produto-qr'));
    expect(foto, findsOneWidget);
    final imagem = tester.widget<Image>(find.descendant(of: foto, matching: find.byType(Image)));
    expect(imagem.fit, BoxFit.contain);
    expect(tester.getBottomLeft(foto).dy, lessThan(tester.getTopLeft(find.byType(QrImageView)).dy));
    expect(find.text('Voltar'), findsNothing);
    await tester.tap(find.byTooltip('Fechar QR Code'));
    await tester.pumpAndSettle();
    expect(find.text('1 unidade disponível'), findsOneWidget);
  });

  testWidgets('exibe orientação uma vez e preserva validade e entrega', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: CarteiraLojaScreen(
          nomeLoja: 'Loja',
          logoLoja: '',
          nomeCliente: 'Cliente',
          onAtualizar: null,
          onVoltar: () {},
          itens: [
            {
              'itvenda_id': 1,
              'nmproduto': 'Produto A',
              'qtitvenda': 1,
              'vrunititvenda': 3,
              'dtcriacao_fmt': '15/11/2026 22:00',
              'dtexpiraitvenda_fmt': '07/02/2027',
            },
            {
              'itvenda_id': 2,
              'nmproduto': 'Produto B',
              'qtitvenda': 1,
              'vrunititvenda': 0,
              'dtexpiraitvenda_fmt': '08/02/2027',
            },
            {
              'itvenda_id': 3,
              'nmproduto': 'Entrega',
              'qtitvenda': 1,
              'tipo_operacao': 'DELIVERY',
              'situacaoentrega': 'EM_ROTA',
              'situacaovenda': 'PAGA',
            },
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Apresente o QR Code para o atendente'), findsOneWidget);
    expect(find.text('Válida até 07/02/2027'), findsOneWidget);
    expect(find.text('Válida até 08/02/2027'), findsOneWidget);
    expect(find.text('QR Code'), findsNWidgets(2));
    expect(find.text('Presentear'), findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      final cor = i == 0 ? Colors.blue.shade700 : Colors.green.shade700;
      final titulo = find.text(i == 0 ? 'Produto A' : 'Produto B');
      final card = tester
          .widgetList<Material>(
            find.ancestor(of: titulo, matching: find.byType(Material)),
          )
          .firstWhere(
            (material) =>
                material.shape is RoundedRectangleBorder &&
                (material.shape as RoundedRectangleBorder).side.width == 1.5,
          );
      expect((card.shape as RoundedRectangleBorder).side.color, cor);
      final presentear = find.widgetWithText(TextButton, 'Presentear').at(i);
      final qr = find.widgetWithText(TextButton, 'QR Code').at(i);
      expect(
        tester
            .widget<TextButton>(presentear)
            .style
            ?.foregroundColor
            ?.resolve({}),
        cor,
      );
      expect(
        tester.widget<TextButton>(qr).style?.foregroundColor?.resolve({}),
        Colors.black,
      );
      expect(tester.widget<TextButton>(qr).style?.backgroundColor?.resolve({}), isNull);
      expect(tester.widget<Text>(find.text('QR Code').at(i)).style?.fontSize,
          tester.widget<Text>(find.text('Presentear').at(i)).style?.fontSize);
      expect(tester.widget<Text>(find.text('QR Code').at(i)).style?.fontWeight,
          FontWeight.w700);
      expect(
        tester.getTopLeft(presentear).dx,
        lessThan(tester.getTopLeft(qr).dx),
      );
    }
    expect(find.textContaining('Data da compra:'), findsNothing);
    expect(find.textContaining('Valor:'), findsNothing);
    expect(find.text('Cortesia'), findsOneWidget);
    expect(find.text('Saiu para entrega'), findsOneWidget);
    expect(find.text('Exibir QR Code de entrega'), findsOneWidget);
    expect(
      find.text('Pagamento realizado. Apresente o QR Code ao motoboy.'),
      findsOneWidget,
    );
  });
}
