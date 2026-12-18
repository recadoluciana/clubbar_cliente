// The payment fields are hosted by Mercado Pago inside the Brick.
// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:web/web.dart' as web;
import '../../widgets/reserva_tempo_banner.dart';
import '../../widgets/pagamento_checkout_app_bar.dart';
import 'mercado_pago_dispositivo_web.dart';

class MercadoPagoBrickScreen extends StatefulWidget {
  const MercadoPagoBrickScreen({
    super.key,
    required this.publicKey,
    required this.amount,
    this.payerEmail = '',
    this.payerDocument = '',
    this.permiteParcelamento = false,
    this.tempoReserva,
    this.nomeLoja = '',
    this.customerId,
    this.cardIds = const [],
    this.cardDetails = const [],
    this.gerarDoisTokens = false,
  });
  final String publicKey;
  final double amount;
  final String payerEmail;
  final String payerDocument;
  final bool permiteParcelamento;
  final ValueListenable<Duration>? tempoReserva;
  final String nomeLoja;
  final String? customerId;
  final List<String> cardIds;
  final List<Map<String, String>> cardDetails;
  final bool gerarDoisTokens;
  @override
  State<MercadoPagoBrickScreen> createState() => _MercadoPagoBrickScreenState();
}

class _MercadoPagoBrickScreenState extends State<MercadoPagoBrickScreen> {
  late final web.HTMLIFrameElement _frame;
  late final String _viewId;
  StreamSubscription<html.MessageEvent>? _subscription;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _viewId = 'mp-brick-${DateTime.now().microsecondsSinceEpoch}';
    final channelBytes = Uint8List(16);
    html.window.crypto!.getRandomValues(channelBytes);
    final channel = base64UrlEncode(channelBytes);
    final config = jsonEncode({
      'key': widget.publicKey,
      'amount': widget.amount,
      'email': widget.payerEmail.trim(),
      'document': widget.payerDocument.replaceAll(RegExp(r'[^0-9]'), ''),
      'permiteParcelamento': widget.permiteParcelamento,
      'channel': channel,
      'parentOrigin': html.window.location.origin,
      'customerId': widget.customerId,
      'cardIds': widget.cardIds,
      'cards': widget.cardDetails,
      'gerarDoisTokens': widget.gerarDoisTokens,
    }).replaceAll('<', r'\u003c');
    _frame = web.HTMLIFrameElement()
      ..style.border = '0'
      ..style.width = '100%'
      ..style.height = '100%'
      ..srcdoc =
          '''<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><script src="https://sdk.mercadopago.com/js/v2"></script><style>#payer-email-group { margin: 16px; font: 14px Arial, sans-serif; } #payer-email-group label { display: block; margin-bottom: 6px; } #payer-email-group input { box-sizing: border-box; width: 100%; padding: 12px; border: 1px solid #aaa; border-radius: 5px; font: inherit; }</style></head><body><div id="payer-email-group" hidden><label for="payer-email">E-mail</label><input id="payer-email" type="email" autocomplete="email" required></div><div id="cardPaymentBrick_container"></div><p id="error" role="alert"></p><script>
const cfg = $config;
function normalizarDeviceId(valor) {
  if (typeof valor !== 'string') return null;
  const id = valor.trim();
  if (!/^[!-~]{1,512}\$/.test(id) || ['null', 'undefined'].includes(id.toLowerCase())) return null;
  return id;
}

async function montarMensagemPagamento(dados) {
  const idDoSdk = normalizarDeviceId(dados.device_id);
  let deviceId;
  // A sessão pertence ao iframe em que o SDK foi inicializado.
  // Aguarde apenas a coleta, sem repetir a criação do token.
  for (let tentativa = 0; ; tentativa++) {
    deviceId = normalizarDeviceId(window.MP_DEVICE_SESSION_ID) ?? idDoSdk;
    if (deviceId || tentativa >= 8) break;
    await new Promise(resolve => setTimeout(resolve, 100));
  }
  return JSON.stringify({
    kind: 'clubbar-mp-card',
    channel: cfg.channel,
    data: {...dados, device_id: deviceId},
  });
}

const emailInput = document.getElementById('payer-email');
emailInput.value = cfg.email;
const hasPrefilledEmail = emailInput.checkValidity();
document.getElementById('payer-email-group').hidden = !hasPrefilledEmail;
const payer = {};
if (hasPrefilledEmail) payer.email = cfg.email;
if (cfg.customerId && cfg.cardIds.length) {
  payer.customerId = cfg.customerId;
  payer.cardsIds = cfg.cardIds;
}
if (/^\\d{11}\$/.test(cfg.document)) payer.identification = {type:'CPF', number:cfg.document};
let submitWatchdog;
document.addEventListener('click', (event) => {
  const button = event.target.closest && event.target.closest('button');
  if (!button || !button.textContent.includes('Pagar')) return;
  clearTimeout(submitWatchdog);
  console.info('Mercado Pago Brick: pagamento solicitado');
  submitWatchdog = setTimeout(() => {
    document.getElementById('error').textContent = 'O Mercado Pago não concluiu a validação. Confira os campos e aguarde antes de tentar novamente.';
    console.warn('Mercado Pago Brick: envio não chegou ao aplicativo');
  }, 15000);
}, true);
async function start() { try {
  const mp = new MercadoPago(cfg.key, {locale:'pt-BR'});
  const usandoCartaoSalvo = !!(cfg.customerId && cfg.cardIds.length);
  if (cfg.gerarDoisTokens && !usandoCartaoSalvo) {
    document.getElementById('payer-email-group').hidden = true;
    const container = document.getElementById('cardPaymentBrick_container');
    container.innerHTML = `<form id="primeira-compra" style="margin:16px;display:flex;flex-direction:column;gap:12px;font:16px Arial,sans-serif">
      <label for="numero">Número do cartão</label><div id="numero" class="campo-pci"></div>
      <label for="validade">Validade</label><div id="validade" class="campo-pci"></div>
      <label for="seguranca">Código de segurança (CVV/CVC)</label><div id="seguranca" class="campo-pci"></div>
      <label for="nome">Nome no cartão</label><input id="nome" required autocomplete="cc-name">
      <label for="cpf">CPF do titular</label><input id="cpf" required inputmode="numeric" maxlength="14">
      <label for="email-cartao">E-mail</label><input id="email-cartao" type="email" required autocomplete="email">
      <button type="submit">Pagar com cartão</button></form>`;
    const style = document.createElement('style');
    style.textContent = '.campo-pci{height:44px;border:1px solid #aaa;border-radius:5px;padding:10px;box-sizing:border-box}#primeira-compra input{padding:12px;font:inherit;border:1px solid #aaa;border-radius:5px}#primeira-compra button{padding:12px;border:0;border-radius:5px;background:#3483fa;color:white;font:inherit}';
    document.head.appendChild(style);
    const number = mp.fields.create('cardNumber', {placeholder:'Número do cartão'});
    number.mount('numero');
    mp.fields.create('expirationDate', {placeholder:'MM/AA'}).mount('validade');
    mp.fields.create('securityCode', {placeholder:'CVV'}).mount('seguranca');
    const cpfInput = document.getElementById('cpf');
    const emailCard = document.getElementById('email-cartao');
    cpfInput.value = cfg.document;
    emailCard.value = cfg.email;
    let bin = '';
    number.on('binChange', event => { bin = event && event.bin || ''; });
    document.getElementById('primeira-compra').addEventListener('submit', async event => {
      event.preventDefault();
      const button = event.currentTarget.querySelector('button');
      const error = document.getElementById('error');
      const cpf = cpfInput.value.replace(/\\D/g, '');
      if (cpf.length !== 11 || !bin) { error.textContent = 'Confira o CPF e o número do cartão.'; return; }
      button.disabled = true;
      error.textContent = 'Validando cartão. Aguarde...';
      try {
        const methods = await mp.getPaymentMethods({bin});
        const method = (methods.results || []).find(item => item.payment_type_id === 'credit_card');
        if (!method || !method.id) throw new Error('Bandeira indisponível');
        const nonPci = {cardholderName:document.getElementById('nome').value.trim(), identificationType:'CPF', identificationNumber:cpf};
        const first = await mp.fields.createCardToken(nonPci);
        const second = await mp.fields.createCardToken(nonPci);
        if (!first || !first.id || !second || !second.id || first.id === second.id) throw new Error('Tokens indisponíveis');
        const form = {token:first.id, token_para_salvar:second.id, payment_method_id:method.id, installments:1,
          payer:{email:emailCard.value.trim(), identification:{type:'CPF', number:cpf}}};
        const mensagem = await montarMensagemPagamento(form);
        let timer;
        const acknowledge = message => {
          if (message.source !== parent || message.origin !== cfg.parentOrigin || message.data !== 'clubbar-mp-card-received') return;
          clearTimeout(timer); window.removeEventListener('message', acknowledge);
        };
        window.addEventListener('message', acknowledge);
        timer = setTimeout(() => { window.removeEventListener('message', acknowledge); error.textContent='Não foi possível enviar o cartão. Tente novamente.'; button.disabled=false; }, 8000);
        parent.postMessage(mensagem, cfg.parentOrigin);
      } catch (_) { error.textContent='Não foi possível validar o cartão. Confira os dados e tente novamente.'; button.disabled=false; }
    });
    return;
  }
  if (usandoCartaoSalvo) {
    const container = document.getElementById('cardPaymentBrick_container');
    const form = document.createElement('form');
    form.style.cssText = 'margin:16px;display:flex;flex-direction:column;gap:14px;font:16px Arial,sans-serif';
    const label = document.createElement('label');
    label.textContent = 'Cartão salvo';
    const select = document.createElement('select');
    select.style.cssText = 'padding:12px;font:inherit';
    for (const card of cfg.cards) {
      const option = document.createElement('option');
      option.value = card.id;
      option.textContent = (card.bandeira || 'Cartão') + ' •••• ' + card.final;
      select.appendChild(option);
    }
    const cvvLabel = document.createElement('label');
    cvvLabel.textContent = 'Código de segurança (CVV/CVC)';
    const cvv = document.createElement('div');
    cvv.id = 'clubbar-security-code';
    cvv.style.cssText = 'height:42px;border:1px solid #aaa;border-radius:5px;padding:8px;box-sizing:border-box';
    const button = document.createElement('button');
    button.type = 'submit';
    button.textContent = 'Pagar';
    button.style.cssText = 'padding:12px;border:0;border-radius:5px;background:#3483fa;color:white;font:inherit';
    form.append(label, select, cvvLabel, cvv, button);
    container.appendChild(form);
    mp.fields.create('securityCode', {placeholder:'CVV'}).mount('clubbar-security-code');
    form.addEventListener('submit', async (event) => {
      event.preventDefault();
      button.disabled = true;
      try {
        const card = cfg.cards.find((item) => item.id === select.value);
        if (!card || !card.bandeira) throw new Error('Cartão indisponível');
        const token = await mp.fields.createCardToken({cardId: card.id});
        if (!token || !token.id) throw new Error('Token indisponível');
        const mensagem = await montarMensagemPagamento({
          token: token.id, payment_method_id: card.bandeira, installments: 1,
        });
        let timer;
        const acknowledge = (message) => {
          if (message.source !== parent || message.origin !== cfg.parentOrigin || message.data !== 'clubbar-mp-card-received') return;
          clearTimeout(timer);
          window.removeEventListener('message', acknowledge);
        };
        window.addEventListener('message', acknowledge);
        timer = setTimeout(() => {
          window.removeEventListener('message', acknowledge);
          document.getElementById('error').textContent = 'Não foi possível enviar o cartão. Tente novamente.';
          button.disabled = false;
        }, 8000);
        parent.postMessage(mensagem, cfg.parentOrigin);
      } catch (_) {
        document.getElementById('error').textContent = 'Não foi possível validar o código de segurança. Confira e tente novamente.';
        button.disabled = false;
      }
    });
    return;
  }
  window.brick = await mp.bricks().create(usandoCartaoSalvo ? 'payment' : 'cardPayment', 'cardPaymentBrick_container', {
    initialization: {amount: cfg.amount, payer},
    customization: {paymentMethods: {minInstallments: 1, maxInstallments: cfg.permiteParcelamento ? 12 : 1, ...(usandoCartaoSalvo ? {creditCard: 'all'} : {})}},
    callbacks: {
      onReady: () => {},
      onError: (error) => {
        clearTimeout(submitWatchdog);
        const type = error && typeof error.type === 'string' && /^[a-zA-Z0-9_-]+\$/.test(error.type) ? error.type : 'desconhecido';
        console.warn('Mercado Pago Brick: falha ao processar o formulário', type);
        if (!document.getElementById('error').textContent) document.getElementById('error').textContent = 'Não foi possível validar o cartão. Confira os dados e tente novamente.';
      },
      onSubmit: async (data) => {
        clearTimeout(submitWatchdog);
        const form = data && (data.formData || data);
        console.info('Mercado Pago Brick: dados recebidos', {token: !!(form && form.token), metodo: !!(form && form.payment_method_id)});
        if (!form || !form.token || !form.payment_method_id) {
          document.getElementById('error').textContent = 'Não foi possível obter os dados tokenizados do cartão. Confira os dados e tente novamente.';
          throw new Error('Dados tokenizados incompletos');
        }
        if (hasPrefilledEmail) {
          if (!emailInput.reportValidity()) {
            throw new Error('Informe um e-mail válido');
          }
          form.payer = {...(form.payer || {}), email: emailInput.value.trim()};
        }
        document.getElementById('error').textContent = 'Enviando pagamento. Aguarde...';
        const mensagem = await montarMensagemPagamento(form);
        return new Promise((resolve, reject) => {
          let timer;
          const acknowledge = (event) => {
            if (event.source !== parent || event.origin !== cfg.parentOrigin || event.data !== 'clubbar-mp-card-received') return;
            clearTimeout(timer);
            window.removeEventListener('message', acknowledge);
            resolve();
          };
          window.addEventListener('message', acknowledge);
          timer = setTimeout(() => {
            window.removeEventListener('message', acknowledge);
            document.getElementById('error').textContent = 'Não foi possível enviar o cartão ao aplicativo. Atualize a página e tente novamente.';
            reject(new Error('Aplicativo não confirmou o recebimento'));
          }, 8000);
          parent.postMessage(mensagem, cfg.parentOrigin);
        });
      }
    }
  });
} catch (e) { document.getElementById('error').textContent = 'Não foi possível carregar o formulário. Confira sua conexão.'; } }
start();
window.addEventListener('pagehide', () => { if (window.brick) window.brick.unmount(); });
</script></body></html>'''.toJS;
    ui_web.platformViewRegistry.registerViewFactory(
      _viewId,
      (int id) => _frame,
    );
    _subscription = html.window.onMessage.listen((event) async {
      if (event.data is String &&
          (event.data as String).contains('clubbar-mp-card') &&
          event.origin != html.window.location.origin) {
        debugPrint('Mercado Pago Brick: mensagem recusada por origem');
      }
      if (_submitted ||
          !mounted ||
          event.origin != html.window.location.origin ||
          event.data is! String) {
        return;
      }
      try {
        final message = jsonDecode(event.data as String);
        if (message is! Map ||
            message['kind'] != 'clubbar-mp-card' ||
            message['channel'] != channel ||
            message['data'] is! Map) {
          return;
        }
        final data = Map<String, dynamic>.from(message['data'] as Map);
        if (data['token'] is! String || data['payment_method_id'] is! String) {
          debugPrint('Mercado Pago Brick: mensagem com dados incompletos');
          return;
        }
        debugPrint(
          'Mercado Pago Brick: dados tokenizados recebidos pelo Client',
        );
        _submitted = true;
        _frame.contentWindow?.postMessage(
          'clubbar-mp-card-received'.toJS,
          html.window.location.origin.toJS,
        );
        final sessaoEnviadaPeloFormulario = data.containsKey('device_id');
        final deviceId = await obterDispositivoMercadoPago(
          formulario: _frame,
          idDoSdk: data.remove('device_id'),
          aguardar: !sessaoEnviadaPeloFormulario,
        );
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        if (deviceId != null) data['device_id'] = deviceId;
        Navigator.of(context).pop(data);
      } catch (_) {
        debugPrint(
          'Mercado Pago Brick: falha ao processar mensagem do formulário',
        );
        return;
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _frame.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: PagamentoCheckoutAppBar(nomeLoja: widget.nomeLoja, tempoReserva: widget.tempoReserva),
    body: Column(
      children: [
        if (widget.tempoReserva != null)
          ReservaTempoBanner(tempo: widget.tempoReserva!),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: HtmlElementView(viewType: _viewId),
            ),
          ),
        ),
      ],
    ),
  );
}
