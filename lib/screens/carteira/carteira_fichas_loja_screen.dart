import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../services/carteira_badge_notifier.dart';
import '../../utils/classificacao_ingresso.dart';
import '../../utils/compartilhar_evento.dart';
import '../../utils/consumo_promocao.dart';
import '../../utils/cpf_utils.dart';
import '../../utils/horario_brasil.dart';
import '../../utils/text_normalizer.dart';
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
  final _busca = TextEditingController();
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
    _busca.dispose();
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

  String _nomeFicha(Map<String, dynamic> item) {
    if (_ingresso(item)) {
      return (item['nmevento'] ?? item['nmproduto'] ?? 'Ingresso').toString();
    }
    return (item['nmproduto'] ?? 'Produto').toString();
  }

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

  Widget _ficha(Map<String, dynamic> item) {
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
    final nome = _nomeFicha(item);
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
    final estiloAcao = TextButton.styleFrom(
      foregroundColor: cor,
      padding: const EdgeInsets.symmetric(horizontal: 8),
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

    Future<void> abrirQr() {
      FocusManager.instance.primaryFocus?.unfocus();
      return _executar(
        () => ingresso
            ? _acoesIngresso.currentState!.abrirQr(item)
            : _acoesProduto.currentState!.abrirQr(item),
      );
    }

    return Material(
      color: AppColors.branco,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        side: BorderSide(color: Color(0xFFE8DFD5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: abrirQr,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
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
                    if (ingresso ? eventoId > 0 : !entrega)
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Builder(
                            builder: (botaoContext) => Tooltip(
                              message: ingresso
                                  ? 'Compartilhar evento'
                                  : 'Presentear produto',
                              child: TextButton.icon(
                                onPressed: ingresso
                                    ? () => compartilharConviteEvento(
                                        context: context,
                                        botaoContext: botaoContext,
                                        eventoId: eventoId,
                                        titulo: nome,
                                        data: dataEvento,
                                        local: local,
                                        endereco: endereco == local
                                            ? ''
                                            : endereco,
                                      )
                                    : () => _executar(
                                        () => _acoesProduto.currentState!
                                            .compartilhar(item),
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
                      dimension: 64,
                      child: url.isEmpty
                          ? placeholder
                          : Image.network(
                              url,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => placeholder,
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        Text(
                          nome,
                          style: TextStyle(
                            color: AppColors.pretoBase,
                            fontWeight: FontWeight.w800,
                            fontSize: ingresso ? 17 : 16,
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
                  Tooltip(
                    message: ingresso
                        ? 'Exibir QR Code do ingresso'
                        : 'Exibir QR Code do produto',
                    child: FilledButton(
                      onPressed: abrirQr,
                      style: FilledButton.styleFrom(
                        foregroundColor: AppColors.branco,
                        backgroundColor: AppColors.pretoBase,
                        minimumSize: const Size(64, 60),
                        padding: const EdgeInsets.all(8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          Icon(
                            Icons.qr_code_rounded,
                            color: Colors.amber,
                            size: 22,
                          ),
                          Text('Ver QR'),
                        ],
                      ),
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

  Widget _conteudo() {
    final pesquisa = normalizarTextoBusca(_busca.text);
    final fichas = pesquisa.isEmpty
        ? _itens
        : _itens.where((item) {
            final nome = normalizarTextoBusca(_nomeFicha(item));
            final participante = normalizarTextoBusca(
              '${item['nmparticipante'] ?? ''}',
            );
            return nome.contains(pesquisa) || participante.contains(pesquisa);
          }).toList();
    final total = _itens.fold(0, (soma, item) {
      return soma + (int.tryParse('${item['qtitvenda'] ?? 1}') ?? 1);
    });

    return Column(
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
          subtitulo: total == 1
              ? '1 item disponível'
              : '$total itens disponíveis',
          maxLinhasTitulo: 2,
          icone: Icons.storefront_rounded,
          imagemAvatarUrl: widget.logoLoja,
          tamanhoAvatar: 48,
        ),
        if (_itens.length >= 8 || _busca.text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: TextField(
              controller: _busca,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Buscar na carteira',
                filled: true,
                fillColor: AppColors.branco,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _busca.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpar busca',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(_busca.clear),
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFE8DFD5)),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        if (_erro != null)
          TextButton(
            onPressed: _atualizar,
            child: Text('$_erro Toque para tentar novamente.'),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _atualizar,
            child: fichas.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
                    children: [
                      Text(
                        _atualizando
                            ? 'Atualizando carteira...'
                            : _itens.isEmpty
                            ? 'Não há itens disponíveis nesta loja.'
                            : 'Nenhum item encontrado.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
                    itemCount: fichas.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, index) => _ficha(fichas[index]),
                  ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.cremeFundo,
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
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: _conteudo(),
      ),
    ),
  );
}
