import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/app_config.dart';
import '../../services/carteira_badge_notifier.dart';
import '../../utils/classificacao_ingresso.dart';
import '../../utils/compartilhar_evento.dart';
import '../../utils/consumo_promocao.dart';
import '../../utils/cpf_utils.dart';
import '../../utils/horario_brasil.dart';
import '../../widgets/clubbar_app_bar.dart';
import '../../widgets/clubbar_page_header.dart';
import 'carteira_ingressos_screen.dart';
import 'carteira_loja_screen.dart';

class CarteiraFichasLojaScreen extends StatefulWidget {
  const CarteiraFichasLojaScreen({
    super.key,
    required this.nomeLoja,
    required this.logoLoja,
    required this.nomeCliente,
    required this.itens,
    required this.onAtualizar,
    required this.onVoltar,
  });

  final String nomeLoja;
  final String logoLoja;
  final String nomeCliente;
  final List<Map<String, dynamic>> itens;
  final Future<List<Map<String, dynamic>>> Function() onAtualizar;
  final VoidCallback onVoltar;

  @override
  State<CarteiraFichasLojaScreen> createState() =>
      _CarteiraFichasLojaScreenState();
}

class _CarteiraFichasLojaScreenState extends State<CarteiraFichasLojaScreen> {
  late List<Map<String, dynamic>> _itens;
  bool _atualizando = false;
  String? _erro;
  final _acoesProduto = GlobalKey<CarteiraLojaScreenState>();
  final _acoesIngresso = GlobalKey<CarteiraIngressosScreenState>();
  bool _acaoEmAndamento = false;
  Timer? _timerValidade;

  @override
  void initState() {
    super.initState();
    _itens = List<Map<String, dynamic>>.from(widget.itens);
    _atualizar();
  }

  @override
  void dispose() {
    _timerValidade?.cancel();
    super.dispose();
  }

  void _agendarValidade() {
    _timerValidade?.cancel();
    final limites = _itens
        .map(
          (item) =>
              (item['dtexpiraevento_restante_segundos'] as num?)?.toDouble(),
        )
        .whereType<double>()
        .toList();
    if (limites.isEmpty) return;
    limites.sort();
    final limite = limites.first;
    final intervalo = limite.clamp(0, 86400).toDouble();
    _timerValidade = Timer(
      Duration(milliseconds: (intervalo * 1000).ceil()),
      () {
        if (!mounted) return;
        if (limite <= intervalo) {
          setState(
            () => _itens.removeWhere((item) {
              final restante =
                  (item['dtexpiraevento_restante_segundos'] as num?)
                      ?.toDouble();
              return restante != null && restante <= limite;
            }),
          );
          CarteiraBadgeNotifier.atualizar();
        }
        _atualizar();
      },
    );
  }

  Future<void> _atualizar() async {
    if (_atualizando) return;
    setState(() {
      _atualizando = true;
      _erro = null;
    });
    try {
      final itens = await widget.onAtualizar();
      if (mounted) {
        setState(() => _itens = List<Map<String, dynamic>>.from(itens));
        _agendarValidade();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _erro = 'Não foi possível atualizar a carteira.');
      }
    } finally {
      if (mounted) setState(() => _atualizando = false);
    }
  }

  bool _ingresso(Map<String, dynamic> item) =>
      '${item['idtipoproduto'] ?? ''}'.trim().toUpperCase() == 'I';

  bool? _cortesia(Map<String, dynamic> item) {
    if (_ingresso(item)) {
      final tipo = '${item['tipopreco'] ?? item['tipoprecoingresso'] ?? ''}'
          .trim()
          .toUpperCase();
      final nome = '${item['nmpreco'] ?? item['nmprecoingresso'] ?? ''}'
          .trim()
          .toUpperCase();
      final partes = '${item['tipo_ingresso'] ?? ''}'.split(
        RegExp(r'\s*[•·]\s*'),
      );
      if (tipo == 'CORTESIA' ||
          nome == 'CORTESIA' ||
          partes.any((parte) => parte.trim().toUpperCase() == 'CORTESIA')) {
        return true;
      }
      if (tipo.isNotEmpty || nome.isNotEmpty) return false;
    }
    final valor = double.tryParse(
      '${item['vrunititvenda'] ?? ''}'.trim().replaceAll(',', '.'),
    );
    return valor == null ? null : valor == 0;
  }

  Future<void> _executar(Future<void> Function() acao) async {
    if (_acaoEmAndamento) return;
    _acaoEmAndamento = true;
    try {
      await acao();
    } finally {
      _acaoEmAndamento = false;
      if (mounted) await _atualizar();
    }
  }

  Widget _ficha(Map<String, dynamic> item, double largura) {
    final ingresso = _ingresso(item);
    final cortesia = _cortesia(item);
    final gratuito = ingressoGratuito(item) && cortesia != true;
    final cor = switch ((cortesia, gratuito)) {
      (true, _) || (_, true) => Colors.green.shade700,
      (false, _) => Colors.blue.shade700,
      _ => Colors.grey.shade700,
    };
    final iconeTipo = ingresso
        ? Icons.confirmation_number_outlined
        : Icons.shopping_bag_outlined;
    final nome =
        (ingresso ? item['nmevento'] ?? item['nmproduto'] : item['nmproduto'])
            ?.toString() ??
        (ingresso ? 'Ingresso' : 'Produto');
    final imagem = (item['urlfotoproduto'] ?? '').toString().trim();
    final url = imagem.isEmpty || imagem.startsWith('http')
        ? imagem
        : '${AppConfig.apiBaseUrl}${imagem.startsWith('/') ? '' : '/'}$imagem';
    final dataEventoFormatada = '${item['dtinicioevento_fmt'] ?? ''}'.trim();
    final inicioEvento = HorarioBrasil.deTextoBrasil(item['dtinicioevento']);
    final dataEvento = dataEventoFormatada.isNotEmpty || inicioEvento == null
        ? dataEventoFormatada
        : DateFormat('dd/MM/yyyy HH:mm').format(inicioEvento);
    final localEvento = '${item['nmlocalevento'] ?? ''}'.trim();
    final local = localEvento.isEmpty ? widget.nomeLoja : localEvento;
    final endereco =
        [
              item['endereco_evento_completo'],
              item['dsendlocevento'],
              item['endereco_estabelecimento'],
            ]
            .map((valor) => '${valor ?? ''}'.trim())
            .firstWhere((valor) => valor.isNotEmpty, orElse: () => '');
    final eventoId = int.tryParse('${item['evento_id'] ?? ''}') ?? 0;
    final validadeProduto = '${item['dtexpiraitvenda_fmt'] ?? ''}'.trim();
    final dataFormatada = (item['dtcriacao_fmt'] ?? '').toString().trim();
    final dataOriginal = (item['dtcriacao'] ?? '').toString().trim();
    final dataBrasil = HorarioBrasil.deTextoBrasil(dataOriginal);
    final data = dataFormatada.contains(':') || dataBrasil == null
        ? dataFormatada
        : DateFormat(
            dataOriginal.contains(':') ? 'dd/MM/yyyy HH:mm' : 'dd/MM/yyyy',
          ).format(dataBrasil);
    final resgate = cortesia == true || gratuito;
    final rotuloData = resgate
        ? 'Resgatado em'
        : cortesia == false
        ? 'Comprado em'
        : 'Data:';
    final dataExibida = resgate
        ? data.replaceFirstMapped(
            RegExp(r'^(\d{2}/\d{2}/\d{4})\s+(\d{1,2}:\d{2})$'),
            (partes) => '${partes[1]} às ${partes[2]}',
          )
        : data;
    final textoData = data.isEmpty
        ? 'Data não informada'
        : '$rotuloData $dataExibida';
    final textoRodape = [
      if (gratuito) 'Ingresso gratuito',
      if (ingresso && data.isNotEmpty) textoData,
    ].join(' · ');
    final participante = '${item['nmparticipante'] ?? ''}'.trim();
    final cpfParticipante = CpfUtils.formatar(
      item['cpfparticipante']?.toString(),
    );
    final historico = item['historico_participantes'];
    final alterado = historico is List && historico.whereType<Map>().isNotEmpty;
    final entrega =
        '${item['tipo_operacao'] ?? ''}'.toUpperCase() == 'DELIVERY';
    final quantidade = int.tryParse('${item['qtitvenda'] ?? 1}') ?? 1;
    final condicao = ingresso
        ? ''
        : condicaoConsumo(item, paraRetirada: !entrega);
    final textoDetalhe = TextStyle(fontSize: 12, color: Colors.grey.shade800);
    final textoDataSecundario = TextStyle(
      fontSize: 11,
      color: Colors.grey.shade700,
    );
    final ladoQr = (largura * .2).clamp(48.0, 88.0).toDouble();
    final estiloAcao = TextButton.styleFrom(
      foregroundColor: cor,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      minimumSize: const Size(44, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      alignment: Alignment.centerLeft,
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
    );
    final estiloIconeIngresso = IconButton.styleFrom(
      foregroundColor: cor,
      minimumSize: const Size(44, 44),
      iconSize: 20,
    );
    final placeholder = ColoredBox(
      color: cor.withValues(alpha: .08),
      child: Center(
        child: Icon(
          ingresso ? iconeTipo : Icons.local_drink_outlined,
          color: cor,
          size: 36,
        ),
      ),
    );

    Future<void> abrirQr() => _executar(
      () => ingresso
          ? _acoesIngresso.currentState!.abrirQr(item)
          : _acoesProduto.currentState!.abrirQr(item),
    );

    return Material(
      color: Colors.white,
      elevation: 2,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: abrirQr,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    Icon(iconeTipo, size: 16, color: Colors.grey.shade800),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 3,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            ingresso ? 'INGRESSO' : 'PRODUTO',
                            style: TextStyle(
                              color: Colors.grey.shade800,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (cortesia == true)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                child: Text(
                                  'Cortesia',
                                  style: TextStyle(
                                    color: cor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (ingresso)
                      Builder(
                        builder: (botaoContext) => IconButton(
                          tooltip: eventoId > 0
                              ? 'Compartilhar evento'
                              : 'Link do evento indisponível',
                          onPressed: eventoId > 0
                              ? () => compartilharConviteEvento(
                                  context: context,
                                  botaoContext: botaoContext,
                                  eventoId: eventoId,
                                  titulo: nome,
                                  data: dataEvento,
                                  local: local,
                                  endereco: endereco == local ? '' : endereco,
                                )
                              : null,
                          style: estiloIconeIngresso,
                          icon: const Icon(Icons.ios_share_rounded),
                        ),
                      )
                    else if (!entrega)
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Tooltip(
                            message: 'Presentear produto',
                            child: TextButton.icon(
                              onPressed: () => _executar(
                                () => _acoesProduto.currentState!.compartilhar(
                                  item,
                                ),
                              ),
                              style: estiloAcao,
                              icon: const Icon(
                                Icons.ios_share_rounded,
                                size: 16,
                              ),
                              label: const Text('Compartilhar'),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox.square(
                      dimension: 80,
                      child: url.isEmpty
                          ? placeholder
                          : Image.network(
                              url,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => placeholder,
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        Text(
                          nome,
                          style: TextStyle(
                            fontWeight: ingresso
                                ? FontWeight.w800
                                : FontWeight.bold,
                            fontSize: ingresso ? 18 : 16,
                          ),
                        ),
                        if (ingresso) ...[
                          if (dataEvento.isNotEmpty)
                            Text(
                              dataEvento,
                              style: textoDetalhe.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          if (local.isNotEmpty)
                            Text(
                              local,
                              style: textoDetalhe.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          if (endereco.isNotEmpty && endereco != local)
                            Text(endereco, style: textoDetalhe),
                        ] else ...[
                          Text(
                            textoData,
                            style: resgate && data.isNotEmpty
                                ? textoDataSecundario
                                : textoDetalhe,
                          ),
                          if (validadeProduto.isNotEmpty)
                            Text(
                              'Válido até $validadeProduto',
                              style: textoDetalhe,
                            ),
                          if (condicao.isNotEmpty)
                            Text(
                              condicao,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.red.shade800,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          if (quantidade > 1)
                            Text('$quantidade unidades', style: textoDetalhe),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox.square(
                    dimension: ladoQr,
                    child: IconButton(
                      onPressed: abrirQr,
                      tooltip: ingresso
                          ? 'Exibir QR Code do ingresso'
                          : 'Exibir QR Code do produto',
                      style: IconButton.styleFrom(
                        foregroundColor: cor,
                        backgroundColor: cor.withValues(alpha: .08),
                        shape: const RoundedRectangleBorder(),
                        padding: EdgeInsets.zero,
                        iconSize: ladoQr * .65,
                      ),
                      icon: const Icon(Icons.qr_code),
                    ),
                  ),
                ],
              ),
              if (ingresso) ...[
                const SizedBox(height: 10),
                Divider(height: 1, color: Colors.grey.shade200),
                Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 3,
                          children: [
                            Text('Participante', style: textoDetalhe),
                            Text(
                              participante.isEmpty
                                  ? 'Nome não informado'
                                  : participante,
                              style: textoDetalhe.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (cpfParticipante.isNotEmpty)
                              Text('CPF $cpfParticipante', style: textoDetalhe),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: alterado
                          ? null
                          : () => _executar(
                              () => _acoesIngresso.currentState!
                                  .alterarParticipante(item),
                            ),
                      tooltip: alterado
                          ? 'Participante já alterado'
                          : 'Alterar participante',
                      style: estiloIconeIngresso,
                      icon: const Icon(Icons.edit_outlined),
                    ),
                  ],
                ),
              ],
              if (textoRodape.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(textoRodape, style: textoDataSecundario),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF6F6F6),
    appBar: ClubbarAppBar(
      titulo: 'Minha Carteira',
      iconeTitulo: Icons.account_balance_wallet_rounded,
      corIconeTitulo: Colors.amber,
      mostrarVoltar: true,
      mostrarLogo: false,
      tituloAlinhadoEsquerda: true,
      onVoltar: widget.onVoltar,
      actions: [
        IconButton(
          onPressed: _atualizando ? null : _atualizar,
          tooltip: 'Atualizar carteira',
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: Column(
      children: [
        Offstage(
          child: CarteiraLojaScreen(
            key: _acoesProduto,
            nomeLoja: widget.nomeLoja,
            logoLoja: widget.logoLoja,
            nomeCliente: widget.nomeCliente,
            itens: const [],
            onAtualizar: widget.onAtualizar,
            onVoltar: widget.onVoltar,
            somenteAcoes: true,
          ),
        ),
        Offstage(
          child: CarteiraIngressosScreen(
            key: _acoesIngresso,
            nomeLoja: widget.nomeLoja,
            logoLoja: widget.logoLoja,
            nomeCliente: widget.nomeCliente,
            itens: const [],
            onAtualizar: widget.onAtualizar,
            onVoltar: widget.onVoltar,
            somenteAcoes: true,
          ),
        ),
        ClubbarPageHeader(
          titulo: widget.nomeLoja,
          subtitulo: 'Clique no item para exibir o QR Code',
          subtituloWidget: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.qr_code_rounded, size: 18, color: Color(0xFF126E36)),
              SizedBox(width: 5),
              Expanded(
                child: Text(
                  'Clique no item para exibir o QR Code',
                  style: TextStyle(
                    color: Color(0xFF126E36),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          icone: Icons.storefront_rounded,
          imagemAvatarUrl: widget.logoLoja,
          tamanhoAvatar: 48,
        ),
        if (_erro != null)
          TextButton(
            onPressed: _atualizar,
            child: Text('$_erro Toque para tentar novamente.'),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _atualizar,
            child: _itens.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 40),
                      Center(
                        child: Text(
                          _atualizando
                              ? 'Atualizando carteira...'
                              : 'Não há itens disponíveis nesta loja.',
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: _itens.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) => LayoutBuilder(
                      builder: (context, limites) =>
                          _ficha(_itens[index], limites.maxWidth),
                    ),
                  ),
          ),
        ),
      ],
    ),
  );
}
