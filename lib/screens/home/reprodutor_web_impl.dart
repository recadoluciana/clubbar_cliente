import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Mantém os elementos e o contexto liberados pelo primeiro toque do usuário.
class ReprodutorWeb {
  static const _silencio =
      'data:audio/wav;base64,UklGRjQAAABXQVZFZm10IBAAAAABAAEAQB8AAIA+AAACABAAZGF0YRAAAAAAAAAAAAAAAAAAAAAAAAAA';

  web.AudioContext? _contexto;
  web.HTMLAudioElement? _musica;
  web.HTMLAudioElement? _voz;
  web.GainNode? _volumeMusica;
  StreamSubscription<web.Event>? _fimVoz;
  Future<void>? _ativacao;
  bool _encerrado = false;

  void ativar() {
    if (_encerrado) return;
    final contexto = _contexto ??= web.AudioContext();
    if (_musica == null) {
      _musica = web.HTMLAudioElement()..crossOrigin = 'anonymous';
      _voz = web.HTMLAudioElement()..crossOrigin = 'anonymous';
      _volumeMusica = contexto.createGain();
      contexto.createMediaElementSource(_musica!).connect(_volumeMusica!);
      _volumeMusica!.connect(contexto.destination);
      contexto.createMediaElementSource(_voz!).connect(contexto.destination);
    }

    // Tudo é iniciado diretamente no toque, antes de aguardar carregamento.
    final liberacoes = <Future<void>>[
      contexto.resume().toDart.then<void>((_) {}),
    ];
    for (final elemento in [_musica!, _voz!]) {
      if (elemento.src.isEmpty) {
        elemento.src = _silencio;
        liberacoes.add(elemento.play().toDart.then<void>((_) {}));
      }
    }
    _ativacao = Future.wait(liberacoes).then<void>((_) {});
    unawaited(_ativacao!.catchError((Object _) {}));
  }

  Future<void> _tocar(web.HTMLAudioElement? elemento, String url) async {
    if (_encerrado || elemento == null || _ativacao == null) {
      throw StateError('Ative o som antes de reproduzir.');
    }
    await _ativacao!.timeout(const Duration(seconds: 10));
    elemento.src = url;
    await elemento.play().toDart;
  }

  Future<void> tocarMusica(String url) => _tocar(_musica, url);

  Future<void> tocarVoz(String url, void Function() terminou) async {
    await _fimVoz?.cancel();
    final elemento = _voz;
    if (_encerrado || elemento == null || _ativacao == null) {
      throw StateError('Ative o som antes de reproduzir.');
    }
    await _ativacao!.timeout(const Duration(seconds: 10));
    elemento.src = url;
    _fimVoz = elemento.onEnded.listen((_) => terminou());
    await elemento.play().toDart;
  }

  Future<void> pararMusica() async {
    try {
      await _ativacao?.timeout(const Duration(seconds: 10));
    } finally {
      _musica?.pause();
    }
  }

  Future<void> pararVoz() async {
    await _fimVoz?.cancel();
    _fimVoz = null;
    try {
      await _ativacao?.timeout(const Duration(seconds: 10));
    } finally {
      _voz?.pause();
    }
  }

  Future<void> definirVolume(double valor) async {
    _volumeMusica?.gain.value = valor;
  }

  Future<void> encerrar() async {
    _encerrado = true;
    try {
      await pararMusica();
    } finally {
      try {
        await pararVoz();
      } finally {
        if (_contexto != null) await _contexto!.close().toDart;
      }
    }
  }
}

ReprodutorWeb? criarReprodutorWeb() => ReprodutorWeb();
