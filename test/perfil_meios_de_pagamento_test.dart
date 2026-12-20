import 'dart:convert';

import 'package:clubbar_cliente/screens/perfil/perfil_screen.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const rotaCartoes = '/pagamentos/mercado-pago/cartoes-globais/me';

  testWidgets('perfil mostra o final e exclui só após confirmação', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'cliente_id': 3});
    FlutterSecureStorage.setMockInitialValues({'access_token': 'sessao-teste'});
    final exclusoes = <String>[];
    var falharExclusao = true;
    final cliente = MockClient((request) async {
      final caminho = request.url.path;
      expect(request.headers['Authorization'], 'Bearer sessao-teste');
      if (caminho == '/clientes/me') {
        return http.Response(
          jsonEncode({'nmcliente': 'Cliente de teste'}),
          200,
        );
      }
      if (caminho == rotaCartoes && request.method == 'GET') {
        return http.Response(
          jsonEncode([
            {
              'id': 'cartao-simulado',
              'final': '0001',
              'bandeira': 'visa',
              'titular': 'Nome fictício',
              'validade': '12/30',
            },
          ]),
          200,
        );
      }
      expect(request.method, 'DELETE');
      expect(caminho, '$rotaCartoes/cartao-simulado');
      exclusoes.add(caminho);
      return falharExclusao
          ? http.Response(
              jsonEncode({'detail': 'Não foi possível excluir o cartão.'}),
              502,
              headers: {'content-type': 'application/json'},
            )
          : http.Response('', 204);
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: PerfilScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meios de pagamento'));
      await tester.pumpAndSettle();

      expect(find.text('Cartão salvo'), findsOneWidget);
      expect(find.text('•••• 0001'), findsOneWidget);
      expect(find.text('Nome fictício'), findsNothing);
      expect(find.text('visa'), findsNothing);
      expect(find.text('12/30'), findsNothing);
      expect(find.text('cartao-simulado'), findsNothing);

      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(exclusoes, isEmpty);

      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir cartão'));
      await tester.pumpAndSettle();
      expect(exclusoes, hasLength(1));
      expect(find.text('•••• 0001'), findsOneWidget);

      falharExclusao = false;
      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir cartão'));
      await tester.pumpAndSettle();
      expect(exclusoes, hasLength(2));
      expect(find.text('•••• 0001'), findsNothing);
      expect(find.text('Nenhum cartão salvo.'), findsOneWidget);
    }, () => cliente);
  });
}
