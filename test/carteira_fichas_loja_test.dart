import 'dart:convert';

import 'package:clubbar_cliente/screens/carteira/carteira_fichas_loja_screen.dart';
import 'package:clubbar_cliente/screens/carteira/carteira_screen.dart';
import 'package:clubbar_cliente/services/main_navigation_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  testWidgets('retira ficha do evento ao expirar e mantém ficha normal', (tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final evento = <String, dynamic>{'itvenda_id': 1, 'idtipoproduto': 'P',
      'nmproduto': 'Ficha do evento', 'qtitvenda': 1, 'dtexpiraevento_restante_segundos': 5};
    final normal = <String, dynamic>{'itvenda_id': 2, 'idtipoproduto': 'P',
      'nmproduto': 'Ficha normal', 'qtitvenda': 1};
    var consultas = 0;
    await tester.pumpWidget(MaterialApp(home: CarteiraFichasLojaScreen(
      nomeLoja: 'Loja', logoLoja: '', nomeCliente: 'Ana', itens: [evento, normal],
      onAtualizar: () async => ++consultas == 1 ? [evento, normal] : [normal], onVoltar: () {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('Ficha do evento'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Ficha do evento'), findsNothing);
    expect(find.text('Ficha normal'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final largura in [320.0, 500.0]) {
    testWidgets('mostra uma ficha por linha com a imagem à esquerda em $largura', (tester) async {
      tester.view.physicalSize = Size(largura, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final itens = <Map<String, dynamic>>[
        {'idtipoproduto': 'I', 'nmevento': 'Primeiro', 'tipopreco': 'INTEIRA', 'vrunititvenda': 5, 'dtcriacao_fmt': '13/12/2026 15:30'},
        {'idtipoproduto': 'P', 'nmproduto': 'Segundo', 'vrunititvenda': 0, 'dtcriacao_fmt': '12/12/2026 14:30', 'urlfotoproduto': 'https://example.test/produto.jpg'},
        {'idtipoproduto': 'P', 'nmproduto': 'Terceiro', 'vrunititvenda': 5},
      ];
      await tester.pumpWidget(MaterialApp(home: CarteiraFichasLojaScreen(
        nomeLoja: 'Loja', logoLoja: '', nomeCliente: 'Ana', itens: itens,
        onAtualizar: () async => itens, onVoltar: () {},
      )));
      await tester.pumpAndSettle();
      final primeiro = tester.getTopLeft(find.text('Primeiro'));
      final segundo = tester.getTopLeft(find.text('Segundo'));
      final terceiro = tester.getTopLeft(find.text('Terceiro'));
      expect(segundo.dx, primeiro.dx);
      expect(terceiro.dx, segundo.dx);
      expect(segundo.dy, greaterThan(primeiro.dy));
      expect(terceiro.dy, greaterThan(segundo.dy));
      final imagemIngresso = find.byWidgetPredicate(
        (w) => w is Icon && w.icon == Icons.confirmation_number_outlined && w.size == 36,
      );
      expect(tester.getRect(imagemIngresso).right, lessThan(primeiro.dx));
      final tipo = tester.getRect(find.text('PRODUTO').first);
      final compartilhar = tester.getRect(find.byTooltip('Presentear produto').first);
      expect(tipo.right, lessThanOrEqualTo(compartilhar.left));
      expect(tipo.bottom, lessThan(segundo.dy));
      expect(compartilhar.bottom, lessThan(segundo.dy));
      final qrIngresso = find.byTooltip('Exibir QR Code do ingresso');
      final qrProduto = find.byTooltip('Exibir QR Code do produto').first;
      final areaQrIngresso = tester.getRect(qrIngresso);
      final areaQrProduto = tester.getRect(qrProduto);
      final tamanhoQr = tester.getSize(qrProduto);
      expect(tester.getSize(qrIngresso), tamanhoQr);
      expect(tamanhoQr.width, greaterThanOrEqualTo(60));
      expect(tamanhoQr.height, greaterThanOrEqualTo(48));
      expect(
        find.descendant(of: qrProduto, matching: find.text('Ver QR')),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      expect(areaQrIngresso.right, closeTo(areaQrProduto.right, .1));
      final resgate = tester.getRect(find.text('Resgatado em 12/12/2026 às 14:30'));
      final nomeProduto = tester.getRect(find.text('Segundo'));
      expect(resgate.top, greaterThan(nomeProduto.bottom));
      expect(resgate.left, nomeProduto.left);
      final foto = find.byType(Image);
      expect(tester.getSize(foto), const Size(64, 64));
      expect(tester.getRect(foto).center.dy, closeTo(areaQrProduto.center.dy, .1));
      expect(tester.widget<Image>(foto).fit, BoxFit.cover);
      expect(
        tester.widget<ClipRRect>(find.ancestor(of: foto, matching: find.byType(ClipRRect))).borderRadius,
        BorderRadius.circular(10),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
    testWidgets('prioriza evento e participante com ações acessíveis em $largura', (tester) async {
      tester.view.physicalSize = Size(largura, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final itens = <Map<String, dynamic>>[{
        'idtipoproduto': 'I', 'evento_id': 7, 'nmevento': 'Ano Novo Hangout',
        'nmparticipante': 'Luciana Correa', 'dtinicioevento_fmt': '31/12/2026 20:00',
        'cpfparticipante': '12345678909', 'nmlocalevento': 'Motor Rock',
        'dsendlocevento': 'Rua Sete de Setembro, 353',
        'nmsetor': 'Setor de teste',
        'dtcriacao_fmt': '30/11/2026 19:29',
        'tipopreco': 'CORTESIA', 'qtitvenda': 1,
      }];
      await tester.pumpWidget(MaterialApp(home: CarteiraFichasLojaScreen(
        nomeLoja: 'Loja', logoLoja: '', nomeCliente: 'Luciana', itens: itens,
        onAtualizar: () async => itens, onVoltar: () {},
      )));
      await tester.pumpAndSettle();
      final alterar = find.byTooltip('Alterar participante');
      final compartilhar = find.byTooltip('Compartilhar evento');
      final qr = tester.getRect(find.byTooltip('Exibir QR Code do ingresso'));
      expect(tester.getSize(alterar).height, greaterThanOrEqualTo(44));
      expect(tester.getSize(compartilhar).height, greaterThanOrEqualTo(44));
      expect(tester.getRect(alterar).overlaps(tester.getRect(compartilhar)), isFalse);
      expect(tester.getRect(compartilhar).bottom, lessThan(tester.getRect(alterar).top));
      expect(qr.top, greaterThan(tester.getRect(compartilhar).bottom));
      expect(qr.bottom, lessThan(tester.getRect(alterar).top));
      expect(qr.left, greaterThan(tester.getRect(find.text('Ano Novo Hangout')).right));
      final textos = [
        'Ano Novo Hangout',
        '31/12/2026 20:00',
        'Motor Rock',
        'Rua Sete de Setembro, 353',
        'Participante',
        'Luciana Correa',
        'CPF 123.456.789-09',
        'Resgatado em 30/11/2026 às 19:29',
      ];
      var ultimaPosicao = 0.0;
      for (final texto in textos) {
        final posicao = tester.getTopLeft(find.text(texto)).dy;
        expect(posicao, greaterThan(ultimaPosicao));
        ultimaPosicao = posicao;
      }
      final fonteDataEvento = tester.widget<Text>(find.text(textos[1])).style!.fontSize!;
      final fonteResgate = tester.widget<Text>(find.text(textos.last)).style!.fontSize!;
      expect(fonteResgate, lessThan(fonteDataEvento));
      expect(find.text('Setor de teste'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('busca itens pelo nome sem distinguir acentos ou caixa', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final itens = <Map<String, dynamic>>[
      {'idtipoproduto': 'P', 'nmproduto': 'Água tônica'},
      {
        'idtipoproduto': 'I',
        'nmevento': 'Noite Clubbar',
        'nmparticipante': 'João',
      },
      for (var numero = 1; numero <= 6; numero++)
        {'idtipoproduto': 'P', 'nmproduto': 'Produto $numero'},
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: CarteiraFichasLojaScreen(
          nomeLoja: 'Loja',
          logoLoja: '',
          nomeCliente: 'Ana',
          itens: itens,
          onAtualizar: () async => itens,
          onVoltar: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    final busca = find.byType(TextField);
    expect(find.text('8 itens disponíveis'), findsOneWidget);
    await tester.enterText(busca, 'AGUA TONICA');
    await tester.pump();
    expect(find.text('Água tônica'), findsOneWidget);
    expect(find.text('Noite Clubbar'), findsNothing);

    await tester.enterText(busca, 'joao');
    await tester.pump();
    expect(find.text('Noite Clubbar'), findsOneWidget);
    expect(find.text('Água tônica'), findsNothing);

    await tester.enterText(busca, 'inexistente');
    await tester.pump();
    expect(find.text('Nenhum item encontrado.'), findsOneWidget);
    await tester.tap(find.byTooltip('Limpar busca'));
    await tester.pump();
    expect(find.text('Água tônica'), findsOneWidget);
    expect(find.text('Noite Clubbar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mostra compra, resgate e retirada junto aos dados da ficha', (tester) async {
    tester.view.physicalSize = const Size(320, 1450);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final itens = <Map<String, dynamic>>[
      {'idtipoproduto': 'I', 'nmevento': 'Ingresso cortesia', 'tipopreco': 'CORTESIA', 'qtitvenda': 1},
      {'idtipoproduto': 'I', 'nmevento': 'Ingresso comprado', 'tipopreco': 'INTEIRA', 'vrunititvenda': 10, 'qtitvenda': 1},
      {'idtipoproduto': 'I', 'nmevento': 'Quinta Black', 'tipopreco': 'INTEIRA', 'vrunititvenda': 0, 'vrtaxaitvenda': 0, 'qtitvenda': 1},
      {
        'idtipoproduto': 'P', 'nmproduto': 'Produto cortesia',
        'vrunititvenda': 0, 'qtitvenda': 1,
        'dtcriacao_fmt': '07/12/2026 23:28', 'dtexpiraitvenda_fmt': '06/01/2027',
      },
      {
        'idtipoproduto': 'P', 'nmproduto': 'Produto comprado',
        'vrunititvenda': 5, 'qtitvenda': 1,
        'dtcriacao_fmt': '13/12/2026', 'dtcriacao': '2026-12-13T18:30:00Z',
        'dtexpiraitvenda_fmt': '13/03/2027', 'consumo_dias': [4],
        'consumo_inicio': '17:00', 'consumo_fim': '20:00',
      },
      {'idtipoproduto': 'P', 'nmproduto': 'Produto sem valor', 'qtitvenda': 1},
    ];
    await tester.pumpWidget(MaterialApp(home: CarteiraFichasLojaScreen(
      nomeLoja: 'Loja', logoLoja: '', nomeCliente: 'Ana', itens: itens,
      onAtualizar: () async => itens, onVoltar: () {},
    )));
    await tester.pumpAndSettle();
    final selosCortesia = find.text('Cortesia');
    expect(selosCortesia, findsNWidgets(2));
    for (final nome in ['Ingresso cortesia', 'Produto cortesia']) {
      final card = find.ancestor(
        of: find.text(nome),
        matching: find.byType(InkWell),
      );
      final selo = find.descendant(of: card, matching: selosCortesia);
      expect(selo, findsOneWidget);
      expect(tester.widget<Text>(selo).style?.color, Colors.green.shade700);
      expect(tester.getRect(selo).bottom, lessThan(tester.getRect(find.text(nome)).top));
    }
    expect(find.text('Compra'), findsNothing);
    expect(find.text('Ingresso gratuito'), findsOneWidget);
    final resgate = find.text('Resgatado em 07/12/2026 às 23:28');
    final validadeCortesia = find.text('Válido até 06/01/2027');
    expect(resgate, findsOneWidget);
    expect(tester.getTopLeft(resgate).dy, greaterThan(tester.getBottomLeft(find.text('Produto cortesia')).dy));
    expect(tester.getTopLeft(validadeCortesia).dy, greaterThan(tester.getBottomLeft(resgate).dy));
    expect(tester.widget<Text>(resgate).style!.fontSize, lessThan(tester.widget<Text>(validadeCortesia).style!.fontSize!));
    expect(find.text('Comprado em 13/12/2026 15:30'), findsOneWidget);
    expect(find.text('Válido até 13/03/2027'), findsOneWidget);
    expect(find.text('Retirar na quinta-feira, de 17:00 às 20:00'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Produto sem valor'), 180);
    expect(find.text('Data não informada'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('ingresso já alterado mantém compartilhamento e bloqueia outra alteração', (tester) async {
    final itens = <Map<String, dynamic>>[{
      'itvenda_id': 11, 'evento_id': 7, 'idtipoproduto': 'I', 'nmevento': 'Festival',
      'qtitvenda': 1, 'historico_participantes': [{'nmparticipantenovo': 'Ana'}],
    }];
    await tester.pumpWidget(MaterialApp(home: CarteiraFichasLojaScreen(
      nomeLoja: 'Loja', logoLoja: '', nomeCliente: 'Ana', itens: itens,
      onAtualizar: () async => itens, onVoltar: () {},
    )));
    await tester.pumpAndSettle();
    final botao = find.widgetWithIcon(IconButton, Icons.edit_outlined);
    expect(tester.widget<IconButton>(botao).onPressed, isNull);
    expect(find.byTooltip('Compartilhar evento'), findsOneWidget);
  });
  testWidgets('seleciona loja e distingue fichas de produto e ingresso', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(MainNavigationController.limparTelasInternas);
    SharedPreferences.setMockInitialValues({'cliente_id': 1, 'nmcliente': 'Ana'});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => 'token');
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    const canalCompartilhar = MethodChannel('dev.fluttercommunity.plus/share');
    MethodCall? compartilhamento;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canalCompartilhar, (chamada) async {
      compartilhamento = chamada;
      return 'compartilhado';
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canalCompartilhar, null));
    final itens = [
      {'loja_id': 1, 'nmloja': 'Loja A', 'itvenda_id': 10, 'produto_id': 3,
        'idtipoproduto': 'P', 'nmproduto': 'Água', 'qtitvenda': 1, 'qrtokenitvenda': 'produto'},
      {'loja_id': 1, 'nmloja': 'Loja A', 'itvenda_id': 11, 'evento_id': 7,
        'idtipoproduto': 'I', 'nmevento': 'Festival', 'nmparticipante': 'Ana',
        'cpfparticipante': '12345678909', 'dtinicioevento': '2026-12-31T20:00:00',
        'qtitvenda': 1, 'qrtokenitvenda': 'ingresso'},
      {'loja_id': 2, 'nmloja': 'Loja B', 'itvenda_id': 12, 'produto_id': 4,
        'idtipoproduto': 'P', 'nmproduto': 'Suco', 'qtitvenda': 1},
    ];
    final client = MockClient((request) async => http.Response(
      jsonEncode(request.url.path.endsWith('/pendentes') ? itens : <String, dynamic>{}), 200,
      headers: {'content-type': 'application/json'}));
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: CarteiraScreen()));
      await tester.pumpAndSettle();
      final barra = find.byType(AppBar);
      final atualizar = find.descendant(
        of: barra,
        matching: find.byTooltip('Atualizar carteira'),
      );
      final sessao = find.descendant(
        of: barra,
        matching: find.widgetWithText(TextButton, 'Ana'),
      );
      expect(
        tester.getRect(atualizar).right,
        lessThanOrEqualTo(tester.getRect(sessao).left),
      );
      expect(find.text('Carteira de Ana'), findsNothing);
      expect(find.text('Loja A'), findsOneWidget);
      expect(find.text('Loja B'), findsOneWidget);
      expect(find.text('1 produto · 1 ingresso'), findsOneWidget);
      expect(find.text('1 produto'), findsOneWidget);
      await tester.tap(find.text('Loja A'));
      final tela = MainNavigationController.telaInterna.value as CarteiraFichasLojaScreen;
      await tester.pumpWidget(MaterialApp(home: tela));
      await tester.pumpAndSettle();
      expect(find.text('PRODUTO'), findsOneWidget);
      expect(find.text('INGRESSO'), findsOneWidget);
      expect(find.text('Água'), findsOneWidget);
      expect(find.text('Festival'), findsOneWidget);
      expect(find.text('Suco'), findsNothing);
      expect(find.text('Compartilhar'), findsNWidgets(2));
      expect(find.text('31/12/2026 20:00'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Festival')).dy,
        greaterThan(tester.getTopLeft(find.text('Água')).dy),
      );
      await tester.tap(find.byTooltip('Exibir QR Code do produto'));
      await tester.pumpAndSettle();
      expect(tester.widget<QrImageView>(find.byType(QrImageView)).key, const ValueKey('CLUBBAR-PRODUTO:produto'));
      expect(find.byKey(const ValueKey('foto-produto-qr')), findsOneWidget);
      await tester.tap(find.byTooltip('Fechar QR Code'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Presentear produto'));
      await tester.pumpAndSettle();
      expect(find.text('Enviar como presente'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Exibir QR Code do ingresso'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.descendant(of: find.byType(Dialog), matching: find.text('Ana')), findsOneWidget);
      expect(find.text('Compartilhar ingresso'), findsOneWidget);
      await tester.tap(find.byTooltip('Fechar QR Code'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Compartilhar evento'));
      await tester.pumpAndSettle();
      expect(compartilhamento?.method, 'share');
      final convite = compartilhamento!.arguments['text'] as String;
      expect(convite, contains('/compartilhar/evento/7'));
      expect(convite, contains('31/12/2026 20:00'));
      expect(convite, isNot(contains('CLUBBAR-INGRESSO')));
      expect(convite, isNot(contains('123.456.789-09')));
      expect(convite, isNot(contains('Ana')));
      await tester.tap(find.byTooltip('Alterar participante'));
      await tester.pumpAndSettle();
      expect(find.text('Nome do novo participante'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
