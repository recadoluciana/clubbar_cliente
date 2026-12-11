class ReprodutorWeb {
  void ativar() {}
  Future<void> tocarMusica(String url) async {}
  Future<void> tocarVoz(String url, void Function() terminou) async {}
  Future<void> pararMusica() async {}
  Future<void> pararVoz() async {}
  Future<void> definirVolume(double valor) async {}
  Future<void> encerrar() async {}
}

ReprodutorWeb? criarReprodutorWeb() => null;
