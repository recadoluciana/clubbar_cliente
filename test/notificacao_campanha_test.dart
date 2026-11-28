import 'package:clubbar_cliente/services/conteudo_notificacao.dart';
import 'package:clubbar_cliente/widgets/notificacao_campanha_overlay.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('payload local preserva título, mensagem e identificador', () {
    const original = ConteudoNotificacao(
      titulo: 'Chá gelado',
      mensagem: 'Venha conhecer',
      envioId: '30',
      urlBanner: 'https://example.com/banner.jpg',
    );
    final lido = ConteudoNotificacao.dePayload(original.serializar())!;
    expect(lido.titulo, original.titulo);
    expect(lido.mensagem, original.mensagem);
    expect(lido.envioId, original.envioId);
    expect(lido.urlBanner, original.urlBanner);
    expect(ConteudoNotificacao.dePayload('30'), isNull);
  });

  testWidgets('mostra notificações abertas antes da tela e mantém a ordem', (
    tester,
  ) async {
    final fila = FilaNotificacoes();
    fila.adicionar(
      ConteudoNotificacao.criar(
        titulo: 'Chá gelado',
        mensagem: 'Copo a Copo: venha conhecer',
      ),
    );
    fila.adicionar(
      ConteudoNotificacao.criar(
        titulo: 'Outra campanha',
        mensagem: 'Outra mensagem',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            NotificacaoCampanhaOverlay(fila: fila, child: child!),
        home: const Scaffold(body: Text('Início')),
      ),
    );
    expect(find.text('Chá gelado'), findsOneWidget);
    expect(find.text('Copo a Copo: venha conhecer'), findsOneWidget);
    await tester.tap(find.text('Fechar'));
    await tester.pump();
    expect(find.text('Outra campanha'), findsOneWidget);
    await tester.tap(find.text('Fechar'));
    await tester.pump();
    expect(find.text('Início'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });
}
