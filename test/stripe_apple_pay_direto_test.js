const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

const script = fs.readFileSync('web/stripe-apple-pay-direto.js', 'utf8');
const api = 'https://api.exemplo.com';
const app = 'https://app.exemplo.com';
const prefixo = '/pagamentos/apple-pay/stripe/';

async function carregarCheckout({erroNoEnvio = false} = {}) {
  const acoes = [];
  const estados = [];
  const eventos = new Map();
  const area = {};
  let montado;
  const express = {
    on: (nome, fn) => eventos.set(nome, fn),
    mount: elemento => { montado = elemento; },
    unmount() {},
    destroy() {},
  };
  const elements = {
    create: () => express,
    submit: async () => {
      acoes.push('elements.submit');
      return erroNoEnvio ? {error: {message: 'Erro simulado'}} : {};
    },
  };
  const window = {
    location: {origin: app},
    Stripe: (_chave, {stripeAccount}) => {
      assert.equal(stripeAccount, 'acct_teste');
      return {
        elements: ({mode, amount, currency, captureMethod}) => {
          assert.deepEqual([mode, amount, currency, captureMethod], ['payment', 1440, 'brl', 'manual']);
          return elements;
        },
        confirmPayment: async opcoes => {
          acoes.push('Stripe.confirmPayment');
          assert.equal(opcoes.clientSecret, 'cs_teste');
          assert.equal(opcoes.confirmParams.return_url, app + '/');
          return {};
        },
      };
    },
  };
  const respostas = {
    'GET intent': {chave_publica: 'pk_teste', conta: 'acct_teste', valor_centavos: 1440, status: 'ABERTO'},
    'POST autorizar': {client_secret: 'cs_teste', status: 'requires_payment_method'},
    'POST confirmar': {status: 'PAGO', url_sucesso: app + '/?pagamento=stripe_apple_pay'},
  };
  vm.runInNewContext(script, {
    window, URL, setTimeout, clearTimeout, AbortController,
    document: {
      createElement: () => ({}),
      head: {append: elemento => elemento.onload()},
    },
    fetch: async (url, opcoes) => {
      assert.equal(url.origin, api);
      assert.equal(url.hash, '');
      assert.equal(opcoes.headers.Authorization, 'Bearer ticket-teste');
      const rota = opcoes.method + ' ' + url.pathname.slice(prefixo.length);
      acoes.push(rota);
      assert.ok(respostas[rota], rota);
      return {ok: true, json: async () => respostas[rota]};
    },
  });
  const desmontar = window.clubbarMontarApplePayStripe(
    area, api + prefixo + 'checkout?embutido=true#ticket-teste', estado => estados.push(estado),
  );
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(montado, area);
  return {acoes, estados, eventos, desmontar};
}

test('monta o Apple Pay no checkout sem criar intenção ao abrir ou fechar a carteira', async () => {
  const checkout = await carregarCheckout();
  checkout.eventos.get('ready')({});
  checkout.eventos.get('availablepaymentmethodschange')({paymentMethods: {applePay: {available: true}}});
  checkout.eventos.get('cancel')?.();
  assert.deepEqual(checkout.acoes, ['GET intent']);
  assert.deepEqual(checkout.estados, ['pronto']);
  checkout.desmontar();
});

test('cria a intenção depois de validar a confirmação da carteira e finaliza a compra', async () => {
  const checkout = await carregarCheckout();
  await checkout.eventos.get('confirm')({
    expressPaymentType: 'apple_pay',
    paymentFailed: () => assert.fail('Falha inesperada na carteira simulada'),
  });
  assert.deepEqual(checkout.acoes, [
    'GET intent', 'elements.submit', 'POST autorizar', 'Stripe.confirmPayment', 'POST confirmar',
  ]);
  assert.equal(checkout.estados.at(-1), 'pago');
  checkout.desmontar();
});

test('erro de submissão da carteira encerra a confirmação sem criar intenção', async () => {
  const checkout = await carregarCheckout({erroNoEnvio: true});
  let falhou = false;
  await checkout.eventos.get('confirm')({
    expressPaymentType: 'apple_pay',
    paymentFailed: () => { falhou = true; },
  });
  assert.equal(falhou, true);
  assert.deepEqual(checkout.acoes, ['GET intent', 'elements.submit']);
  assert.equal(checkout.estados.at(-1), 'erro');
  checkout.desmontar();
});
