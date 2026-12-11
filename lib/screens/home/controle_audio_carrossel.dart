/// Serializa as trocas para que uma reprodução atrasada não se sobreponha
/// ao evento selecionado mais recentemente.
class ControleAudioCarrossel {
  ControleAudioCarrossel({required this.tocar, required this.parar});

  final Future<void> Function(String url) tocar;
  final Future<void> Function() parar;
  Future<void> _fila = Future.value();
  int _geracao = 0;
  bool _encerrado = false;

  Future<void> selecionar(String url) {
    final geracao = ++_geracao;
    return _enfileirar(() async {
      if (_encerrado || geracao != _geracao) return;
      try {
        await parar();
        if (_encerrado || geracao != _geracao || url.isEmpty) return;
        await tocar(url);
      } catch (_) {
        // Uma falha de uma seleção já substituída não pertence ao card atual.
        if (_encerrado || geracao != _geracao) return;
        rethrow;
      }
    });
  }

  Future<void> silenciar() {
    _geracao++;
    return _enfileirar(parar);
  }

  Future<void> encerrar() {
    _encerrado = true;
    _geracao++;
    return _enfileirar(parar);
  }

  Future<void> _enfileirar(Future<void> Function() operacao) {
    final resultado = _fila.then((_) => operacao());
    _fila = resultado.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return resultado;
  }
}
