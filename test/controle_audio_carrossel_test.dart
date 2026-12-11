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
        if (primeira) {
          primeira = false;
          await espera.future;
        }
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

  test('abaixa música durante a fala e restaura ao terminar', () async {
    final acoes = <String>[];
    late void Function() terminou;
    final controle = ControleAudioCarrossel(
      parar: () async => acoes.add('parar música'),
      pararNarracao: () async => acoes.add('parar voz'),
      definirVolume: (v) async => acoes.add('volume $v'),
      tocar: (url) async => acoes.add('música $url'),
      tocarNarracao: (url, callback) async {
        acoes.add('voz $url');
        terminou = callback;
      },
    );
    await controle.selecionar('musica', narracao: 'voz');
    expect(acoes, [
      'parar música',
      'parar voz',
      'volume 0.25',
      'música musica',
      'voz voz',
    ]);
    terminou();
    await Future<void>.delayed(Duration.zero);
    expect(acoes.last, 'volume 1.0');
  });

  test(
    'narração sem música toca e conclusão antiga não altera novo evento',
    () async {
      final acoes = <String>[];
      late void Function() terminou;
      final controle = ControleAudioCarrossel(
        parar: () async {},
        pararNarracao: () async {},
        definirVolume: (v) async => acoes.add('volume $v'),
        tocar: (url) async => acoes.add(url),
        tocarNarracao: (url, callback) async {
          acoes.add(url);
          terminou = callback;
        },
      );
      await controle.selecionar('', narracao: 'voz');
      expect(acoes, ['volume 0.25', 'voz']);
      final terminouAnterior = terminou;
      await controle.selecionar('próxima', narracao: 'nova voz');
      final antes = List<String>.from(acoes);
      terminouAnterior();
      await Future<void>.delayed(Duration.zero);
      expect(acoes, antes);
      terminou();
      await Future<void>.delayed(Duration.zero);
      expect(acoes.last, 'volume 1.0');
    },
  );
}
