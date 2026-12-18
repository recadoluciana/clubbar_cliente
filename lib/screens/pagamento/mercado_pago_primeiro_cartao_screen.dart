import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../widgets/pagamento_checkout_app_bar.dart';
import '../../widgets/reserva_tempo_banner.dart';
import 'mercado_pago_emissor_js.dart';

/// Formulário móvel com campos de cartão hospedados pelo Mercado Pago.
class MercadoPagoPrimeiroCartaoScreen extends StatefulWidget {
  const MercadoPagoPrimeiroCartaoScreen({
    super.key,
    required this.publicKey,
    required this.email,
    required this.documento,
    required this.nomeLoja,
    this.confirmarPrimeiroPagamento,
    this.tempoReserva,
    this.somenteSalvar = false,
  }) : assert(somenteSalvar || confirmarPrimeiroPagamento != null);

  final String publicKey;
  final String email;
  final String documento;
  final String nomeLoja;
  final Future<bool> Function(Map<String, dynamic>)? confirmarPrimeiroPagamento;
  final ValueListenable<Duration>? tempoReserva;
  final bool somenteSalvar;

  @override
  State<MercadoPagoPrimeiroCartaoScreen> createState() =>
      _MercadoPagoPrimeiroCartaoScreenState();
}

class _MercadoPagoPrimeiroCartaoScreenState
    extends State<MercadoPagoPrimeiroCartaoScreen> {
  WebViewController? _controller;
  bool _recebido = false;
  Completer<String?>? _tokenDeSalvamento;

  Future<void> _receberMensagem(JavaScriptMessage message) async {
    if (!mounted) return;
    final Object? decoded;
    try {
      decoded = jsonDecode(message.message);
    } on FormatException {
      return;
    }
    if (decoded is! Map<String, dynamic>) return;
    final token = decoded['token'];
    final rota = ModalRoute.of(context);
    if (widget.somenteSalvar) {
      if (!_recebido &&
          decoded['kind'] == 'salvamento' &&
          token is String &&
          token.isNotEmpty &&
          rota?.isCurrent == true) {
        _recebido = true;
        Navigator.of(context).pop({
          'token_para_salvar': token,
          'dados_cartao': decoded['dados_cartao'],
        });
      }
      return;
    }
    if (decoded['kind'] == 'salvamento') {
      final solicitacao = _tokenDeSalvamento;
      if (solicitacao != null && !solicitacao.isCompleted) {
        solicitacao.complete(
          token is String && token.isNotEmpty ? token : null,
        );
      }
      return;
    }
    final bandeira = decoded['payment_method_id'];
    if (_recebido ||
        decoded['kind'] != 'pagamento' ||
        token is! String ||
        token.isEmpty ||
        bandeira is! String ||
        bandeira.isEmpty ||
        rota == null ||
        !rota.isCurrent) {
      return;
    }
    setState(() => _recebido = true);
    String? tokenParaSalvar;
    if (await widget.confirmarPrimeiroPagamento!(decoded) &&
        mounted &&
        rota.isCurrent) {
      final solicitacao = _tokenDeSalvamento = Completer<String?>();
      final controller = _controller!;
      try {
        tokenParaSalvar = await controller
            .runJavaScript('void window.clubbarSalvarCartaoAprovado?.()')
            .then((_) => solicitacao.future)
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        // A confirmação da compra prossegue quando o salvamento falha.
      }
      if (tokenParaSalvar == token) tokenParaSalvar = null;
    }
    if (mounted && rota.isCurrent) {
      final payer = decoded['payer'] as Map?;
      final documento = payer?['identification'] as Map?;
      Navigator.of(context).pop({
        'token_para_salvar': tokenParaSalvar,
        'dados_cartao': {'email': payer?['email'], 'cpf': documento?['number']},
      });
    }
  }

  @override
  void initState() {
    super.initState();
    final config = jsonEncode({
      'key': widget.publicKey,
      'email': widget.email.trim(),
      'document': widget.documento.replaceAll(RegExp(r'[^0-9]'), ''),
      'somenteSalvar': widget.somenteSalvar,
    }).replaceAll('<', r'\u003c');
    try {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..addJavaScriptChannel(
          'ClubbarCartao',
          onMessageReceived: _receberMensagem,
        )
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (request) =>
                request.isMainFrame &&
                    request.url != 'about:blank' &&
                    request.url != 'https://app.clubbar.com.br/'
                ? NavigationDecision.prevent
                : NavigationDecision.navigate,
          ),
        )
        ..loadHtmlString(
          '''<!doctype html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1">
<script src="https://sdk.mercadopago.com/js/v2"></script>
<style>body{font:16px Arial,sans-serif}form{margin:16px;display:flex;flex-direction:column;gap:12px}
.pci{height:44px;border:1px solid #aaa;border-radius:5px;padding:10px;box-sizing:border-box}
input{padding:12px;font:inherit;border:1px solid #aaa;border-radius:5px}
button{padding:12px;border:0;border-radius:5px;background:#3483fa;color:white;font:inherit}</style>
</head><body><form id="cartao">
<label for="numero">Número do cartão</label><div id="numero" class="pci"></div>
<label for="validade">Validade</label><div id="validade" class="pci"></div>
<label for="seguranca">Código de segurança (CVV/CVC)</label><div id="seguranca" class="pci"></div>
<label for="nome">Nome no cartão</label><input id="nome" autocomplete="cc-name" required>
<label for="cpf">CPF do titular</label><input id="cpf" inputmode="numeric" maxlength="14" required>
<label for="email">E-mail do titular do cartão</label><input id="email" type="email" required autocomplete="email" maxlength="160">
<div id="emissor-campo" hidden><label for="emissor">Emissor do cartão</label> <select id="emissor"></select></div>
<button type="submit">Pagar com cartão</button><p id="erro" role="alert"></p></form>
<script>const cfg=$config;const erro=document.getElementById('erro');
$mercadoPagoEmissorJs
document.getElementById('cpf').value=cfg.document;document.getElementById('email').value=cfg.email;
if(cfg.somenteSalvar)document.querySelector('button').textContent='Salvar cartão';
try{const mp=new MercadoPago(cfg.key,{locale:'pt-BR'});
const numero=mp.fields.create('cardNumber',{placeholder:'Número do cartão'});numero.mount('numero');
mp.fields.create('expirationDate',{placeholder:'MM/AA'}).mount('validade');
mp.fields.create('securityCode',{placeholder:'CVV'}).mount('seguranca');let bin='';
const emissor = criarSeletorEmissor(mp);
numero.on('binChange', event => {
  const atual = event?.bin || '';
  if (atual !== bin) emissor.limpar();
  bin = atual;
});
document.getElementById('cartao').addEventListener('submit',async event=>{
event.preventDefault();const formulario=event.currentTarget;const button=formulario.querySelector('button');
if(button.disabled)return;
const cpf=document.getElementById('cpf').value.replace(/\\D/g,'');
if(cpf.length!==11||!bin){erro.textContent='Confira o CPF e o número do cartão.';return}
button.disabled=true;erro.textContent='Validando cartão. Aguarde...';
try{
const binDaCompra = bin;
const methods = await mp.getPaymentMethods({bin: binDaCompra});
const method=(methods.results||[]).find(item=>item.payment_type_id==='credit_card');
if(!method||!method.id)throw Error('Bandeira indisponível');
const issuerId = cfg.somenteSalvar ? null : await emissor.obter(method, binDaCompra);
if (bin !== binDaCompra) {
  emissor.limpar();
  throw new EmissorCartaoError('O número do cartão mudou. Confira os dados e tente novamente.');
}
const dados={cardholderName:document.getElementById('nome').value.trim(),identificationType:'CPF',identificationNumber:cpf};
const pagamento = await mp.fields.createCardToken(dados);
if (!pagamento?.id) throw Error('Token de cartão indisponível');
if (cfg.somenteSalvar) {
  const dadosCartao = {email:document.getElementById('email').value.trim(),cpf};
  ClubbarCartao.postMessage(JSON.stringify({kind:'salvamento',token:pagamento.id,dados_cartao:dadosCartao}));
  return;
}
window.clubbarSalvarCartaoAprovado = async () => {
  window.clubbarSalvarCartaoAprovado = null;
  let token = null;
  try {
    const salvamento = await mp.fields.createCardToken(dados);
    if (salvamento?.id && salvamento.id !== pagamento.id) token = salvamento.id;
  } catch (_) {}
  ClubbarCartao.postMessage(JSON.stringify({kind:'salvamento', token}));
};
erro.textContent = 'Confirmando pagamento. Aguarde...';
formulario.inert = true;
const mensagem = {kind:'pagamento',token:pagamento.id,payment_method_id:method.id,installments:1,payer:{email:document.getElementById('email').value.trim(),identification:{type:'CPF',number:cpf}}};
if (issuerId) mensagem.issuer_id = issuerId;
ClubbarCartao.postMessage(JSON.stringify(mensagem));
} catch (falha) {
  formulario.inert = false;
  erro.textContent = falha instanceof EmissorCartaoError
    ? falha.message
    : 'Não foi possível validar o cartão. Confira os dados e tente novamente.';
  button.disabled = false;
}
});}catch(_){erro.textContent='Não foi possível carregar o formulário de cartão.'}</script></body></html>''',
          baseUrl: 'https://app.clubbar.com.br/',
        );
    } catch (_) {
      // Algumas plataformas não possuem uma implementação de WebView.
      _controller = null;
    }
  }

  @override
  void dispose() {
    final solicitacao = _tokenDeSalvamento;
    if (solicitacao != null && !solicitacao.isCompleted) solicitacao.complete();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_recebido,
    child: Scaffold(
      appBar: PagamentoCheckoutAppBar(
        nomeLoja: widget.nomeLoja,
        tempoReserva: widget.tempoReserva,
        mostrarVoltar: !_recebido,
      ),
      body: Column(
        children: [
          if (widget.tempoReserva != null)
            ReservaTempoBanner(tempo: widget.tempoReserva!),
          Expanded(
            child: _controller == null
                ? const Center(
                    child: Text(
                      'Pagamento com cartão indisponível neste dispositivo.',
                    ),
                  )
                : WebViewWidget(controller: _controller!),
          ),
        ],
      ),
    ),
  );
}
