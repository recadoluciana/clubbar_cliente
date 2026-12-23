import 'dart:convert';

import 'package:clubbar_cliente/screens/produtos_loja/produto_compartilhado_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('foto preenche a largura acima do nome e abre inteira ao tocar', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final api = MockClient((request) async {
      final Object dados = switch (request.url.path) {
        '/lojas/8/cardapio-publicado' => {
          'categorias': [
            {
              'itens': [
                {
                  'produto_id': 1,
                  'nmproduto': 'Petit gâteau com sorvete',
                  'vrprecoprod': 26,
                  'urlfotoproduto': 'https://example.invalid/petit-gateau.png',
                },
              ],
            },
          ],
        },
        '/lojas/dados_loja/8' => {'loja_id': 8, 'nmloja': 'Forró do X'},
        _ => throw StateError('Consulta inesperada: ${request.url.path}'),
      };
      return http.Response(
        jsonEncode(dados),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ProdutoCompartilhadoScreen(produtoId: 1, lojaId: 8),
        ),
      );
      await tester.pumpAndSettle();

      final imagem = find.byType(Image);
      final nome = find.text('Petit gâteau com sorvete');
      final foto = tester.getRect(imagem);
      expect(foto.left, 0);
      expect(foto.right, 390);
      expect(foto.height, closeTo(390 * 9 / 16, 0.01));
      expect(tester.getTopLeft(nome).dy - foto.bottom, 12);
      expect(tester.widget<Image>(imagem).fit, BoxFit.cover);

      await tester.tap(imagem);
      await tester.pumpAndSettle();

      final visualizador = find.byType(VisualizacaoFotoProduto);
      expect(visualizador, findsOneWidget);
      final fotoCompleta = find.descendant(
        of: visualizador,
        matching: find.byType(Image),
      );
      expect(tester.widget<Image>(fotoCompleta).fit, BoxFit.contain);
    }, () => api);
  });

  testWidgets('foto permite aumentar e diminuir o zoom', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: VisualizacaoFotoProduto(
            url: 'https://example.invalid/foto.png',
          ),
        ),
      ),
    );
    await tester.pump();
    final controle = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    expect(controle.value.getMaxScaleOnAxis(), 1);
    await tester.tap(find.byTooltip('Aumentar foto'));
    await tester.pump();
    expect(controle.value.getMaxScaleOnAxis(), 1.5);
    await tester.tap(find.byTooltip('Diminuir foto'));
    await tester.pump();
    expect(controle.value.getMaxScaleOnAxis(), 1);
  });
}
