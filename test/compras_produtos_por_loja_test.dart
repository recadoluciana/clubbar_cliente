import 'package:clubbar_cliente/screens/pedidos/compras_produtos_por_loja.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:clubbar_cliente/screens/pedidos/meus_pedidos_screen.dart';
import 'package:clubbar_cliente/screens/pedidos/compras_cortesias_screen.dart';
import 'package:clubbar_cliente/utils/classificacao_ingresso.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('conta ingressos pagos e gratuitos da loja', () {
    final compras = <Map<String, dynamic>>[
      {
        'loja_id': 1,
        'itens': [
          {'idtipoproduto': 'I', 'vrunititvenda': 2},
          {'idtipoproduto': 'I', 'vrunititvenda': 3},
          {'idtipoproduto': 'I', 'vrunititvenda': 0},
          {'idtipoproduto': 'P', 'vrunititvenda': 4},
        ],
      },
      {
        'loja_id': 2,
        'itens': [
          {'idtipoproduto': 'I', 'vrunititvenda': 5},
        ],
      },
    ];
    expect(contarIngressosComprados(compras, 'id:1'), 3);
    expect(contarIngressosComprados(compras, 'id:2'), 1);
  });
  test('ingressos da mesma compra permanecem individuais', () {
    final compras = <Map<String, dynamic>>[
      {
        'venda_id': 45,
        'itens': [
          {'itvenda_id': 1},
          {'itvenda_id': 2},
        ],
      },
      {
        'venda_id': 46,
        'itens': [
          {'itvenda_id': 3},
        ],
      },
    ];
    final itens = itensIndividuais(compras);
    expect(itens.map((e) => e.item['itvenda_id']), [1, 2, 3]);
    expect(itens.map((e) => e.compra['venda_id']), [45, 45, 46]);
  });
  test('bloqueia a compra inteira mesmo quando item utilizado está oculto pelo filtro', () {
    final compra = <String, dynamic>{
      'itens': [
        {'sititvenda': 'ATIVO', 'identregaitvenda': 'NAO'},
      ],
      'itens_todos': [
        {'sititvenda': 'ATIVO', 'identregaitvenda': 'NAO'},
        {'sititvenda': 'ATIVO', 'identregaitvenda': 'SIM', 'vrunititvenda': 0},
      ],
    };
    expect(compraPossuiItemUtilizado(compra), isTrue);
    expect(
      compraPossuiItemUtilizado({
        'itens': [
          {'sititvenda': 'ATIVO', 'identregaitvenda': 'NAO'},
        ],
      }),
      isFalse,
    );
  });
  test('inclui ingressos gratuitos e cortesias na lista de ingressos', () {
    expect(
      exibirItemComprado({'idtipoproduto': 'P', 'vrunititvenda': 0}),
      isFalse,
    );
    expect(
      exibirItemComprado({'idtipoproduto': 'I', 'vrunititvenda': '0.00'}),
      isTrue,
    );
    expect(exibirItemComprado({'idtipoproduto': 'I', 'vrunititvenda': 0, 'eh_cortesia': true}), isTrue);
    expect(ingressoGratuito({'idtipoproduto': 'I', 'vrunititvenda': 0, 'vrtaxaitvenda': 0}), isTrue);
    expect(ingressoGratuito({'idtipoproduto': 'I', 'vrunititvenda': 0, 'vrtaxaitvenda': 2.99}), isFalse);
    expect(
      exibirItemComprado({'idtipoproduto': 'P', 'vrunititvenda': 2.4}),
      isTrue,
    );
    expect(
      exibirItemComprado({'idtipoproduto': 'I', 'vrunititvenda': 30}),
      isTrue,
    );
    expect(exibirItemComprado({'idtipoproduto': 'P'}), isTrue);
    expect(mostrarPrecoCompra(0), isFalse);
    expect(mostrarPrecoCompra('0.00'), isFalse);
    expect(mostrarPrecoCompra(2.4), isTrue);
    expect(mostrarPrecoCompra('3.00'), isTrue);
  });
  testWidgets('as categorias abrem as compras da loja selecionada', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(
        home: MeusPedidosScreen(lojaChave: 'id:2', lojaNome: 'Copo a Copo'),
      ),
    );
    expect(find.text('Copo a Copo'), findsOneWidget);
    for (final (opcao, tipo) in [('Ingressos', 'I'), ('Produtos comprados', 'P')]) {
      await tester.tap(find.text(opcao));
      await tester.pumpAndSettle();
      final destino = tester.widget<PedidosPorTipoScreen>(
        find.byType(PedidosPorTipoScreen),
      );
      expect(destino.tipo, tipo);
      expect(destino.lojaChave, 'id:2');
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Cortesias resgatadas'));
    await tester.pumpAndSettle();
    final cortesias = tester.widget<CortesiasResgatadasScreen>(
      find.byType(CortesiasResgatadasScreen),
    );
    expect(cortesias.lojaChave, 'id:2');
  });
  test('separa compras por ID da loja, mesmo com nomes iguais', () {
    final compras = <Map<String, dynamic>>[
      {'loja_id': 1, 'nmloja': 'Bar', 'venda_id': 10},
      {'loja_id': 2, 'nmloja': 'Bar', 'venda_id': 20},
      {'loja_id': 1, 'nmloja': 'Bar', 'venda_id': 11},
    ];
    final grupos = agruparComprasPorLoja(compras);
    expect(grupos.length, 2);
    expect(comprasDaLoja(compras, 'id:1').map((c) => c['venda_id']), [10, 11]);
    expect(comprasDaLoja(compras, 'id:2').map((c) => c['venda_id']), [20]);
  });
}
