import 'dart:async';

import 'package:clubbar_cliente/screens/home/controle_audio_carrossel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('troca a música e para ao selecionar evento sem áudio', () async {
    final acoes = <String>[];
    final controle = ControleAudioCarrossel(
      parar: () async => acoes.add('parar'),
      tocar: (url) async => acoes.add(url),
    );
    await controle.selecionar('evento-a.mp3');
    await controle.selecionar('evento-b.mp3');
    await controle.selecionar('');
    expect(acoes, ['parar', 'evento-a.mp3', 'parar', 'evento-b.mp3', 'parar']);
  });

  test('descarta seleções antigas e interrompe ao sair', () async {
    final espera = Completer<void>();
    final acoes = <String>[];
    var primeira = true;
    final controle = ControleAudioCarrossel(
      parar: () async {
        acoes.add('parar');
        if (primeira) { primeira = false; await espera.future; }
      },
      tocar: (url) async => acoes.add(url),
    );
    final anterior = controle.selecionar('antiga');
    await Future<void>.delayed(Duration.zero);
    final nova = controle.selecionar('nova');
    espera.complete();
    await Future.wait([anterior, nova]);
    expect(acoes, ['parar', 'parar', 'nova']);
    await controle.encerrar();
    expect(acoes.last, 'parar');
  });

  test('falha de áudio não impede o próximo evento de tocar', () async {
    final acoes = <String>[];
    final controle = ControleAudioCarrossel(
      parar: () async => acoes.add('parar'),
      tocar: (url) async {
        acoes.add(url);
        if (url == 'falha') throw StateError('áudio indisponível');
      },
    );
    await expectLater(controle.selecionar('falha'), throwsStateError);
    await controle.selecionar('proximo');
    expect(acoes, ['parar', 'falha', 'parar', 'proximo']);
  });

  test('ignora falha atrasada ao mudar de evento', () async {
    final espera = Completer<void>();
    final acoes = <String>[];
    final controle = ControleAudioCarrossel(
      parar: () async => acoes.add('parar'),
      tocar: (url) async {
        acoes.add(url);
        if (url == 'anterior') await espera.future;
      },
    );
    final anterior = controle.selecionar('anterior');
    await Future<void>.delayed(Duration.zero);
    final proximo = controle.selecionar('proximo');
    espera.completeError(StateError('falha anterior'));
    await Future.wait([anterior, proximo]);
    expect(acoes, ['parar', 'anterior', 'parar', 'proximo']);
  });
}
