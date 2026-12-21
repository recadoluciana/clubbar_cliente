(() => {
  let carregamentoStripe;

  function carregarStripe() {
    carregamentoStripe ??= new Promise((resolve, reject) => {
      const script = document.createElement('script');
      script.src = 'https://js.stripe.com/endive/stripe.js';
      function falhar() {
        clearTimeout(prazo);
        script.remove();
        reject(new Error('Não foi possível carregar o Apple Pay.'));
      }
      const prazo = setTimeout(falhar, 12000);
      script.onload = () => {
        clearTimeout(prazo);
        resolve(window.Stripe);
      };
      script.onerror = falhar;
      document.head.append(script);
    }).catch(erro => {
      carregamentoStripe = undefined;
      throw erro;
    });
    return carregamentoStripe;
  }

  window.clubbarMontarApplePayStripe = (container, urlCheckout, callback) => {
    const checkout = new URL(urlCheckout);
    const autorizacao = {Authorization: `Bearer ${checkout.hash.slice(1)}`};
    const estadosEmConfirmacao = ['requires_capture', 'succeeded', 'processing'];
    let express;
    let descartado = false;
    let autorizando = false;
    let prazoDisponibilidade;
    let recebeuDisponibilidade = false;

    function avisar(estado, detalhe = '') {
      if (!descartado) callback(estado, detalhe);
    }

    async function chamar(acao, method) {
      const controller = new AbortController();
      const prazo = setTimeout(() => controller.abort(), 15000);
      try {
        const resposta = await fetch(new URL(acao, checkout), {
          method, headers: autorizacao, credentials: 'omit',
          redirect: 'error', signal: controller.signal,
        });
        const dados = await resposta.json();
        if (!resposta.ok) {
          throw new Error(typeof dados.detail === 'string' ? dados.detail : 'Erro no Apple Pay.');
        }
        return dados;
      } finally {
        clearTimeout(prazo);
      }
    }

    function concluir(dados) {
      if (dados?.status === 'PAGO') {
        avisar('pago', dados.url_sucesso);
        return true;
      }
      if (dados?.status === 'CANCELADO') {
        avisar('cancelado');
        return true;
      }
      return false;
    }

    async function acompanhar() {
      if (!descartado) {
        express?.unmount();
        avisar('processando');
      }
      if (concluir(await chamar('confirmar', 'POST').catch(() => null))) return;
      for (const intervalo of [1000, 2000, 4000, 8000, 12000, 15000, 15000]) {
        if (descartado) return;
        await new Promise(resolve => setTimeout(resolve, intervalo));
        if (descartado || concluir(await chamar('situacao', 'GET').catch(() => null))) return;
      }
      avisar('aguardando');
    }

    function atualizarDisponibilidade(disponivel) {
      if (autorizando || descartado) return;
      if (!disponivel) {
        prazoDisponibilidade ??= setTimeout(() => avisar('indisponivel'), 3000);
        return;
      }
      clearTimeout(prazoDisponibilidade);
      prazoDisponibilidade = undefined;
      avisar('pronto');
    }

    async function montar() {
      const [config, Stripe] = await Promise.all([chamar('intent', 'GET'), carregarStripe()]);
      if (descartado || concluir(config)) return;
      if (estadosEmConfirmacao.includes(config.status)) {
        await acompanhar();
        return;
      }
      const stripe = Stripe(config.chave_publica, {stripeAccount: config.conta, locale: 'pt-BR'});
      const elements = stripe.elements({
        mode: 'payment', amount: config.valor_centavos, currency: 'brl',
        captureMethod: 'manual', allowedPaymentMethodTypes: ['card'],
      });
      express = elements.create('expressCheckout', {
        buttonHeight: 52,
        paymentMethods: {
          applePay: 'auto', googlePay: 'never', link: 'never', paypal: 'never', amazonPay: 'never', klarna: 'never',
        },
      });
      express.on('availablepaymentmethodschange', ({paymentMethods}) => {
        recebeuDisponibilidade = true;
        atualizarDisponibilidade(paymentMethods?.applePay?.available === true);
      });
      express.on('ready', ({availablePaymentMethods}) => {
        if (!recebeuDisponibilidade) atualizarDisponibilidade(availablePaymentMethods?.applePay === true);
      });
      express.on('loaderror', () => {
        if (!autorizando) avisar('indisponivel');
      });
      express.on('confirm', async event => {
        if (descartado || autorizando || event.expressPaymentType !== 'apple_pay') {
          event.paymentFailed();
          return;
        }
        autorizando = true;
        clearTimeout(prazoDisponibilidade);
        prazoDisponibilidade = undefined;
        avisar('processando');
        try {
          const envio = await elements.submit();
          if (envio.error || descartado) throw new Error();
          const intent = await chamar('autorizar', 'POST');
          if (concluir(intent)) return;
          if (!estadosEmConfirmacao.includes(intent.status)) {
            if (!intent.client_secret || descartado) throw new Error();
            const resultado = await stripe.confirmPayment({
              elements, clientSecret: intent.client_secret, redirect: 'if_required',
              confirmParams: {return_url: new URL('/', window.location.origin).href},
            });
            if (resultado.error) throw new Error();
          }
        } catch (_) {
          event.paymentFailed();
          autorizando = false;
          avisar('erro');
          return;
        }
        await acompanhar();
      });
      express.mount(container);
    }

    montar().catch(() => avisar('indisponivel'));
    return () => {
      descartado = true;
      clearTimeout(prazoDisponibilidade);
      express?.destroy();
    };
  };
})();
