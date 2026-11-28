import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';

class ConteudoNotificacao {
  const ConteudoNotificacao({
    required this.titulo,
    required this.mensagem,
    this.envioId,
    this.urlBanner,
  });
  final String titulo;
  final String mensagem;
  final String? envioId;
  final String? urlBanner;

  String serializar() => jsonEncode({
    'titulo': titulo,
    'mensagem': mensagem,
    'envio_id': envioId,
    'url_banner': urlBanner,
  });

  static ConteudoNotificacao? dePayload(String? payload) {
    if (payload == null) return null;
    try {
      final dados = jsonDecode(payload);
      if (dados is! Map) return null;
      return criar(
        titulo: dados['titulo']?.toString(),
        mensagem: dados['mensagem']?.toString(),
        envioId: dados['envio_id']?.toString(),
        urlBanner: dados['url_banner']?.toString(),
      );
    } catch (_) {
      return null;
    }
  }

  static ConteudoNotificacao? criar({
    String? titulo,
    String? mensagem,
    String? envioId,
    String? urlBanner,
  }) {
    final texto = mensagem?.trim() ?? '';
    final nome = titulo?.trim() ?? '';
    if (nome.isEmpty && texto.isEmpty) return null;
    return ConteudoNotificacao(
      titulo: nome.isEmpty ? 'Notificação' : nome,
      mensagem: texto,
      envioId: envioId,
      urlBanner: urlBanner,
    );
  }
}

class FilaNotificacoes {
  final ValueNotifier<ConteudoNotificacao?> atual = ValueNotifier(null);
  final Queue<ConteudoNotificacao> _pendentes = Queue();

  void adicionar(ConteudoNotificacao? conteudo) {
    if (conteudo == null) return;
    if (atual.value == null) {
      atual.value = conteudo;
    } else {
      _pendentes.add(conteudo);
    }
  }

  void fechar() =>
      atual.value = _pendentes.isEmpty ? null : _pendentes.removeFirst();
}
