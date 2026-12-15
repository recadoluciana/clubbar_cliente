import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../widgets/pagamento_checkout_app_bar.dart';
import '../../widgets/reserva_tempo_banner.dart';

/// Formulário móvel com campos de cartão hospedados pelo Mercado Pago.
class MercadoPagoPrimeiroCartaoScreen extends StatefulWidget {
  const MercadoPagoPrimeiroCartaoScreen({
    super.key,
    required this.publicKey,
    required this.email,
    required this.documento,
    required this.nomeLoja,
    this.tempoReserva,
  });

  final String publicKey;
  final String email;
  final String documento;
  final String nomeLoja;
  final ValueListenable<Duration>? tempoReserva;

  @override
  State<MercadoPagoPrimeiroCartaoScreen> createState() =>
      _MercadoPagoPrimeiroCartaoScreenState();
}

class _MercadoPagoPrimeiroCartaoScreenState
    extends State<MercadoPagoPrimeiroCartaoScreen> {
  WebViewController? _controller;
  bool _recebido = false;

  @override
  void initState() {
    super.initState();
    final config = jsonEncode({
      'key': widget.publicKey,
      'email': widget.email.trim(),
      'document': widget.documento.replaceAll(RegExp(r'[^0-9]'), ''),
    }).replaceAll('<', r'\u003c');
    try {
      _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('ClubbarCartao', onMessageReceived: (message) {
        if (_recebido || !mounted) return;
        try {
          final decoded = jsonDecode(message.message);
          if (decoded is! Map) return;
          final data = Map<String, dynamic>.from(decoded);
          if (data['token'] is! String ||
              data['token_para_salvar'] is! String ||
              data['payment_method_id'] is! String) {
            return;
          }
          if ((data['token'] as String).isEmpty ||
              (data['token_para_salvar'] as String).isEmpty ||
              data['token'] == data['token_para_salvar']) {
            return;
          }
          _recebido = true;
          Navigator.of(context).pop(data);
        } catch (_) {
          // Mensagens inválidas nunca iniciam pagamentos.
        }
      })
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (request) => request.isMainFrame &&
                request.url != 'about:blank' &&
                request.url != 'https://app.clubbar.com.br/'
            ? NavigationDecision.prevent
            : NavigationDecision.navigate,
      ))
      ..loadHtmlString('''<!doctype html><html><head>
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
<label for="email">E-mail</label><input id="email" type="email" autocomplete="email" required>
<button type="submit">Pagar com cartão</button><p id="erro" role="alert"></p></form>
<script>const cfg=$config;const erro=document.getElementById('erro');
document.getElementById('cpf').value=cfg.document;document.getElementById('email').value=cfg.email;
try{const mp=new MercadoPago(cfg.key,{locale:'pt-BR'});
const numero=mp.fields.create('cardNumber',{placeholder:'Número do cartão'});numero.mount('numero');
mp.fields.create('expirationDate',{placeholder:'MM/AA'}).mount('validade');
mp.fields.create('securityCode',{placeholder:'CVV'}).mount('seguranca');let bin='';
numero.on('binChange',event=>{bin=event&&event.bin||''});
document.getElementById('cartao').addEventListener('submit',async event=>{
event.preventDefault();const button=event.currentTarget.querySelector('button');
const cpf=document.getElementById('cpf').value.replace(/\\D/g,'');
if(cpf.length!==11||!bin){erro.textContent='Confira o CPF e o número do cartão.';return}
button.disabled=true;erro.textContent='Validando cartão. Aguarde...';
try{const methods=await mp.getPaymentMethods({bin});
const method=(methods.results||[]).find(item=>item.payment_type_id==='credit_card');
if(!method||!method.id)throw Error('Bandeira indisponível');
const dados={cardholderName:document.getElementById('nome').value.trim(),identificationType:'CPF',identificationNumber:cpf};
const primeiro=await mp.fields.createCardToken(dados);const segundo=await mp.fields.createCardToken(dados);
if(!primeiro||!primeiro.id||!segundo||!segundo.id||primeiro.id===segundo.id)throw Error('Tokens indisponíveis');
ClubbarCartao.postMessage(JSON.stringify({token:primeiro.id,token_para_salvar:segundo.id,payment_method_id:method.id,installments:1,payer:{email:document.getElementById('email').value.trim(),identification:{type:'CPF',number:cpf}}}));
}catch(_){erro.textContent='Não foi possível validar o cartão. Confira os dados e tente novamente.';button.disabled=false}
});}catch(_){erro.textContent='Não foi possível carregar o formulário de cartão.'}</script></body></html>''',
          baseUrl: 'https://app.clubbar.com.br/');
    } catch (_) {
      // Algumas plataformas não possuem uma implementação de WebView.
      _controller = null;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PagamentoCheckoutAppBar(
            nomeLoja: widget.nomeLoja, tempoReserva: widget.tempoReserva),
        body: Column(children: [
          if (widget.tempoReserva != null)
            ReservaTempoBanner(tempo: widget.tempoReserva!),
          Expanded(
            child: _controller == null
                ? const Center(child: Text('Pagamento com cartão indisponível neste dispositivo.'))
                : WebViewWidget(controller: _controller!),
          ),
        ]),
      );
}
