const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const fonte = fs.readFileSync(path.join(
  __dirname, '../lib/screens/pagamento/mercado_pago_brick_web.dart',
), 'utf8');
const encontrado = fonte.match(/<script>\r?\n(const cfg = \$config;[\s\S]*?)<\/script>/);
assert.ok(encontrado, 'O código do iframe precisa estar disponível para o teste');
const script = encontrado[1].replaceAll('\\\\', '\\').replaceAll('\\$', '$');
const emissorJs = fs.readFileSync(path.join(
  __dirname, '../lib/screens/pagamento/mercado_pago_emissor_js.dart',
), 'utf8').split("'''")[1];

function formulario(modo, sessao, { falharSalvamento = false, emissores, sessaoApos = 2 } = {}) {
  const origem = 'https://checkout.example';
  const callbacks = {};
  const elementos = new Map();
  const mensagens = [];
  const confirmacoes = new Set();
  let tokens = 0;
  let leituras = 0;
  let consultasEmissor = 0;

  function elemento(tipo) {
    return {
      tipo, value: tipo === 'select' ? 'cartao-salvo' : '',
      style: {}, textContent: '', hidden: false, eventos: {},
      addEventListener(evento, fn) { this.eventos[evento] = fn; },
      append() {},
      appendChild(filho) { if (filho.tipo === 'form') this.formulario = filho; },
      replaceChildren() { this.value = ''; },
      focus() {},
      checkValidity() { return true; },
      reportValidity() { return true; },
    };
  }

  const document = {
    head: elemento('head'),
    createElement: elemento,
    addEventListener() {},
    getElementById(id) {
      if (!elementos.has(id)) elementos.set(id, elemento(id));
      return elementos.get(id);
    },
  };
  const window = {
    addEventListener(nome, fn) {
      if (nome === 'message') confirmacoes.add(fn);
    },
    removeEventListener(nome, fn) {
      if (nome === 'message') confirmacoes.delete(fn);
    },
  };
  const parent = {
    get location() { throw Error('O iframe tentou ler a localização do pai'); },
    postMessage(serializado, destino) {
      assert.equal(destino, origem);
      mensagens.push(JSON.parse(serializado));
      queueMicrotask(() => {
        for (const confirmar of confirmacoes) {
          confirmar({ source: parent, origin: origem, data: 'clubbar-mp-card-received' });
        }
      });
    },
  };
  class MercadoPago {
    fields = {
      create: () => ({ mount() {}, on(_, fn) { fn({ bin: '123456' }); } }),
      createCardToken: async () => {
        tokens++;
        if (tokens === 2 && falharSalvamento) throw Error('Falha na tokenização');
        return { id: 'token-ficticio-' + tokens };
      },
    };
    async getPaymentMethods() {
      return { results: [{
        id: 'visa', payment_type_id: 'credit_card', issuer: { id: 12 },
        additional_info_needed: emissores ? ['issuer_id'] : [],
      }] };
    }
    async getIssuers(dados) {
      consultasEmissor++;
      assert.equal(dados.paymentMethodId, 'visa');
      assert.equal(dados.bin, '123456');
      return emissores;
    }
    bricks() {
      return {
        create: async (_, __, cfg) => Object.assign(callbacks, cfg.callbacks),
      };
    }
  }
  const cfg = {
    parentOrigin: origem, channel: 'canal-ficticio', email: 'comprador@example.test',
    document: '12345678900', amount: 10, key: 'chave-ficticia',
    cards: [{ id: 'cartao-salvo', bandeira: 'visa', final: '0000', issuer_id: '24' }],
    cardIds: modo === 'salvo' ? ['cartao-salvo'] : [],
    customerId: modo === 'salvo' ? 'cliente-ficticio' : null,
    primeiraCompra: modo === 'novo',
  };
  const contexto = {
    document, window, parent, MercadoPago,
    console: { info() {}, warn() {} },
    setTimeout(fn, tempo) {
      if (tempo === 100) {
        queueMicrotask(() => {
          leituras++;
          if (leituras === sessaoApos && sessao !== undefined) {
            window.MP_DEVICE_SESSION_ID = sessao;
          }
          fn();
        });
      }
      return 1;
    },
    clearTimeout() {},
  };
  vm.runInNewContext(
    script.replace('$config', JSON.stringify(cfg)).replace('$mercadoPagoEmissorJs', () => emissorJs),
    contexto,
  );
  const botaoPagar = elemento('button');

  return {
    mensagens,
    async enviar() {
      if (modo === 'novo') {
        document.getElementById('nome').value = 'Comprador Teste';
        await document.getElementById('primeira-compra').eventos.submit({
          currentTarget: { querySelector: () => botaoPagar },
          preventDefault() {},
        });
      } else if (modo === 'salvo') {
        // O formulário salvo é criado dentro do contêiner pelo checkout.
        const card = document.getElementById('cardPaymentBrick_container');
        await card.formulario.eventos.submit({ preventDefault() {} });
      } else {
        await callbacks.onSubmit({ formData: { token: 'token-do-brick', payment_method_id: 'visa' } });
      }
    },
    async aprovar(alteracoes = {}) {
      await Promise.all([...confirmacoes].map(callback => callback({
        source: parent,
        origin: origem,
        data: 'clubbar-mp-card-approved:canal-ficticio',
        ...alteracoes,
      })));
    },
    tokens: () => tokens,
    leituras: () => leituras,
    consultasEmissor: () => consultasEmissor,
    selecionarEmissor: id => { document.getElementById('emissor').value = id; },
  };
}

for (const modo of ['novo', 'salvo', 'brick']) {
  test('leva o identificador do iframe ao pagamento com cartão ' + modo, async () => {
    const tela = formulario(modo, ' sessao-ficticia-do-iframe ');
    await tela.enviar();
    assert.equal(tela.mensagens.length, 1);
    const [mensagem] = tela.mensagens;
    assert.equal(mensagem.kind, 'clubbar-mp-card');
    assert.equal(mensagem.channel, 'canal-ficticio');
    assert.equal(mensagem.data.device_id, 'sessao-ficticia-do-iframe');
    assert.equal(mensagem.data.issuer_id, { novo: '12', salvo: '24' }[modo]);
    assert.equal(tela.consultasEmissor(), 0);
    assert.equal(tela.leituras(), 2);
    assert.equal(tela.tokens(), modo === 'brick' ? 0 : 1);
  });
}

test('omite um identificador inválido após a espera e envia um único token de cobrança', async () => {
  const tela = formulario('novo', 'sessao\r\ninvalida');
  await tela.enviar();
  assert.equal(tela.mensagens.length, 1);
  assert.equal(tela.mensagens[0].data.device_id, null);
  assert.equal(tela.leituras(), 12);
  assert.equal(tela.tokens(), 1);
});

test('envia a sessão tardia do iframe com o mesmo token de pagamento', async () => {
  const tela = formulario('novo', 'sessao-tardia', { sessaoApos: 11 });
  await tela.enviar();
  assert.equal(tela.tokens(), 1);
  assert.equal(tela.mensagens.length, 1);
  assert.equal(tela.mensagens[0].data.device_id, 'sessao-tardia');
});

test('solicita a seleção do emissor correto antes de gerar o token', async () => {
  const tela = formulario('novo', 'sessao-ficticia', { emissores: [
    { id: 54, name: 'Banco A' }, { id: '55', name: 'Banco B' },
  ] });
  await tela.enviar();
  assert.equal(tela.tokens(), 0);
  assert.deepEqual(tela.mensagens, []);
  tela.selecionarEmissor('55');
  await tela.enviar();
  assert.equal(tela.tokens(), 1);
  assert.equal(tela.consultasEmissor(), 1);
  assert.equal(tela.mensagens[0].data.issuer_id, '55');
});

test('usa o emissor único retornado sem pedir seleção', async () => {
  const tela = formulario('novo', 'sessao-ficticia', { emissores: [{ id: 54, name: 'Banco A' }] });
  await tela.enviar();
  assert.equal(tela.tokens(), 1);
  assert.equal(tela.consultasEmissor(), 1);
  assert.equal(tela.mensagens[0].data.issuer_id, '54');
});

test('tokeniza o cartão para salvar uma única vez após a aprovação do checkout', async () => {
  const tela = formulario('novo', 'sessao-ficticia');
  await Promise.all([tela.enviar(), tela.enviar()]);
  assert.equal(tela.tokens(), 1);
  assert.equal(tela.mensagens.length, 1);
  assert.equal(tela.mensagens[0].data.token, 'token-ficticio-1');
  assert.equal('token_para_salvar' in tela.mensagens[0].data, false);
  await tela.aprovar({ source: {} });
  await tela.aprovar({ origin: 'https://outra-origem.example' });
  await tela.aprovar({ data: 'clubbar-mp-card-approved:outro-canal' });
  assert.equal(tela.tokens(), 1);
  await Promise.all([tela.aprovar(), tela.aprovar()]);
  assert.equal(tela.tokens(), 2);
  assert.deepEqual(tela.mensagens[1], {
    kind: 'clubbar-mp-card-save', channel: 'canal-ficticio', token: 'token-ficticio-2',
  });
  assert.equal(tela.mensagens.length, 2);
});

test('reporta falha na segunda tokenização sem reenviar a cobrança', async () => {
  const tela = formulario('novo', 'sessao-ficticia', { falharSalvamento: true });
  await tela.enviar();
  await tela.aprovar();
  assert.equal(tela.tokens(), 2);
  assert.deepEqual(tela.mensagens.map(({ kind }) => kind), [
    'clubbar-mp-card', 'clubbar-mp-card-save',
  ]);
  assert.equal(tela.mensagens[1].token, null);
});

test('o formulário móvel solicita o token de salvamento só após confirmação', async () => {
  const fonteMovel = fs.readFileSync(path.join(
    __dirname, '../lib/screens/pagamento/mercado_pago_primeiro_cartao_screen.dart',
  ), 'utf8');
  const scriptMovel = fonteMovel.match(/<script>(const cfg=\$config;[\s\S]*?)<\/script>/)[1];
  const mensagens = [];
  const campos = new Map();
  const botao = { disabled: false };
  const form = {
    addEventListener(_, fn) { this.enviar = fn; },
    querySelector: () => botao,
  };
  const window = {};
  let tokens = 0;
  class MercadoPago {
    fields = {
      create: () => ({ mount() {}, on(_, fn) { fn({ bin: '123456' }); } }),
      createCardToken: async () => ({ id: 'token-movel-' + ++tokens }),
    };
    async getPaymentMethods() {
      return { results: [{ id: 'visa', payment_type_id: 'credit_card', issuer: { id: 12 } }] };
    }
  }
  vm.runInNewContext(
    scriptMovel.replaceAll('\\\\', '\\').replace('$config', JSON.stringify({
      key: 'chave-ficticia', email: 'comprador@example.test', document: '12345678900',
    })).replace('$mercadoPagoEmissorJs', () => emissorJs),
    {
      window,
      MercadoPago,
      ClubbarCartao: { postMessage: data => mensagens.push(JSON.parse(data)) },
      document: {
        getElementById(id) {
          if (id === 'cartao') return form;
          if (!campos.has(id)) campos.set(id, { value: 'Comprador Teste', replaceChildren() {} });
          return campos.get(id);
        },
      },
    },
  );
  await form.enviar({ currentTarget: form, preventDefault() {} });
  assert.equal(tokens, 1);
  assert.deepEqual(mensagens.map(({ kind }) => kind), ['pagamento']);
  assert.equal(mensagens[0].token, 'token-movel-1');
  assert.equal(mensagens[0].issuer_id, '12');
  await window.clubbarSalvarCartaoAprovado();
  assert.equal(window.clubbarSalvarCartaoAprovado, null);
  assert.equal(tokens, 2);
  assert.deepEqual(mensagens[1], { kind: 'salvamento', token: 'token-movel-2' });
});
