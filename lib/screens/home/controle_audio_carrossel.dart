/// Serializa as trocas para que uma reprodução atrasada não se sobreponha
/// ao evento selecionado mais recentemente.
class ControleAudioCarrossel {
  ControleAudioCarrossel({
    required this.tocar,
    required this.parar,
    this.tocarNarracao,
    this.pararNarracao,
    this.definirVolume,
  });

  final Future<void> Function(String url) tocar;
  final Future<void> Function() parar;
  final Future<void> Function(String, void Function())? tocarNarracao;
  final Future<void> Function()? pararNarracao;
  final Future<void> Function(double)? definirVolume;
  Future<void> _fila = Future.value();
  int _geracao = 0;
  bool _encerrado = false;

  Future<void> selecionar(String url, {String narracao = ''}) {
    final geracao = ++_geracao;
    return _enfileirar(() async {
      if (_encerrado || geracao != _geracao) return;
      try {
        await parar();
        await pararNarracao?.call();
        if (_encerrado || geracao != _geracao) return;
        final temNarracao = narracao.isNotEmpty && tocarNarracao != null;
        await definirVolume?.call(temNarracao ? 0.25 : 1.0);
        if (_encerrado || geracao != _geracao) return;
        Object? erroMusica;
        if (url.isNotEmpty) {
          try {
            await tocar(url);
          } catch (erro) {
            erroMusica = erro;
          }
        }
        if (_encerrado || geracao != _geracao) return;
        if (temNarracao) {
          try {
            await tocarNarracao!(narracao, () {
              _enfileirar(() async {
                if (!_encerrado && geracao == _geracao)
                  await definirVolume?.call(1.0);
              }).catchError((Object _) {});
            });
          } catch (_) {
            await definirVolume?.call(1.0);
            rethrow;
          }
        }
        if (erroMusica != null) throw erroMusica;
      } catch (_) {
        // Uma falha de uma seleção já substituída não pertence ao card atual.
        if (_encerrado || geracao != _geracao) return;
        rethrow;
      }
    });
  }

  Future<void> silenciar() {
    _geracao++;
    return _enfileirar(() async {
      await parar();
      await pararNarracao?.call();
    });
  }

  Future<void> encerrar() {
    _encerrado = true;
    _geracao++;
    return _enfileirar(() async {
      await parar();
      await pararNarracao?.call();
    });
  }

  Future<void> _enfileirar(Future<void> Function() operacao) {
    final resultado = _fila.then((_) => operacao());
    _fila = resultado.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return resultado;
  }
}
