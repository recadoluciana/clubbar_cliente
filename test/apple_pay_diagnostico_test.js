const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

const source = fs.readFileSync('web/apple-pay-diagnostico.js', 'utf8');
function setup(hostname) {
  const events = [];
  class Xhr {
    open() {}
    send() { if (this.listener) this.listener.call(this); }
    addEventListener(_, fn) { this.listener = fn; }
  }
  const window = {
    location: { hostname, href: `https://${hostname}/` },
    XMLHttpRequest: Xhr,
    fetch: async () => ({ status: 403 }),
    dispatchEvent: event => events.push(event),
  };
  class CustomEvent { constructor(type, init) { this.type = type; this.detail = init.detail; } }
  vm.runInNewContext(source, { window, URL, CustomEvent, WeakMap, Number });
  return { window, events };
}

test('não instala instrumentação em produção', () => {
  assert.equal(setup('app.clubbar.com.br').window.clubbarApplePayIniciarDiagnostico, undefined);
});

test('registra somente fase e código HTTP da API Apple Pay, e restaura os métodos', async () => {
  const { window, events } = setup('dev-app.clubbar.com.br');
  const original = window.fetch;
  window.clubbarApplePayIniciarDiagnostico();
  await window.fetch('https://api.mercadopago.com/applepay/v1/session?token=segredo');
  await window.fetch('https://example.com/applepay/v1/session?token=segredo');
  assert.equal(events.length, 1);
  assert.equal(events[0].detail, 'sessao:403');
  assert.equal(JSON.stringify(events).includes('segredo'), false);
  window.clubbarApplePayEncerrarDiagnostico();
  assert.equal(window.fetch, original);
});

test('observa XMLHttpRequest sem alterar o resultado nem guardar dados do pagamento', () => {
  const { window, events } = setup('dev-app.clubbar.com.br');
  window.clubbarApplePayIniciarDiagnostico();
  const xhr = new window.XMLHttpRequest();
  xhr.status = 500;
  xhr.open('POST', 'https://api.mercadopago.com/applepay/v1/session');
  xhr.send('dados confidenciais');
  assert.equal(events[0].detail, 'sessao:500');
  assert.equal(JSON.stringify(events).includes('confidenciais'), false);
  window.clubbarApplePayEncerrarDiagnostico();
});
