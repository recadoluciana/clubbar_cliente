import 'dart:convert';

import 'package:clubbar_cliente/screens/home/home_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Home oculta produtora na lista, mantendo seu evento', (tester) async {
    SharedPreferences.setMockInitialValues({});
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(canal, null));
    final agora = DateTime.now();
    final abertura = agora.subtract(const Duration(minutes: 5));
    final fechamento = agora.add(const Duration(minutes: 381));
    String hhmm(DateTime data) =>
        '${data.hour.toString().padLeft(2, '0')}:${data.minute.toString().padLeft(2, '0')}';

    final client = MockClient((request) async {
      Object body = [];
      if (request.url.path == '/lojas/listar_todas_ativas') {
        body = [
          {'loja_id': 3, 'nmloja': 'Produtora Binatto', 'atendimentofisico': 'N', 'dsdetalhadaloja': 'Samba e música instrumental'},
          {'loja_id': 4, 'nmloja': 'Bar teste', 'atendimentofisico': 'S', 'dsdetalhadaloja': 'Rodas de samba e música brasileira'},
          {'loja_id': 5, 'nmloja': 'Bar legado', 'aberto24x7': 'S'},
        ];
      } else if (request.url.path == '/lojas/4/horarios') {
        body = [
          {
            'dia_semana': abertura.weekday,
            'fechado': false,
            'hora_abertura': hhmm(abertura),
            'hora_fechamento': hhmm(fechamento),
            'fecha_dia_seguinte': abertura.day != fechamento.day,
          },
        ];
      } else if (request.url.path == '/campanhas-doacao/participantes') {
        body = {'participantes': []};
      } else if (request.url.path == '/eventos/proximos') {
        body = [
          {'evento_id': 5, 'loja_id': 3, 'nmtituloevento': 'Evento da produtora',
           'dtinicioevento': '2099-12-31T20:00:00', 'nmloja': 'Produtora Binatto'},
        ];
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.bySemanticsLabel('Evento da produtora'), findsOneWidget);
      expect(find.text('Produtora Binatto'), findsOneWidget);
      expect(find.text('Bar teste'), findsOneWidget);
      expect(find.text('Bar legado'), findsOneWidget);
      final aviso = find.textContaining(
        RegExp(r'^Fecha em 6 horas e (20|21) minutos$'),
      );
      expect(aviso, findsOneWidget);
      expect(tester.widget<Text>(aviso).style?.color, Colors.red.shade700);
      expect(find.text('Aberto 24 horas (seg-dom)'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Binatto');
      await tester.pump();
      expect(find.text('Nenhum bar ou casa noturna encontrado.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'SAMBA E MUSICA');
      await tester.pump();
      expect(find.text('Bar teste'), findsOneWidget);
      expect(find.text('Bar legado'), findsNothing);
      expect(find.text('Produtora Binatto'), findsNothing);
      expect(find.text('Nenhum bar ou casa noturna encontrado.'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
