const mercadoPagoEmissorJs = r'''
class EmissorCartaoError extends Error {}

function criarSeletorEmissor(mp) {
  const campo = document.getElementById('emissor-campo');
  const select = document.getElementById('emissor');
  let binConsultado;
  let metodoConsultado;
  let emissores = [];

  function idDoEmissor(emissor) {
    const id = String(emissor?.id ?? '').trim();
    return /^[1-9][0-9]*$/.test(id) ? id : null;
  }

  function limpar() {
    campo.hidden = true;
    select.replaceChildren();
    binConsultado = null;
    metodoConsultado = null;
    emissores = [];
  }

  async function obter(metodo, bin) {
    if (!metodo.additional_info_needed?.includes('issuer_id')) {
      limpar();
      return idDoEmissor(metodo.issuer);
    }
    if (binConsultado !== bin || metodoConsultado !== metodo.id) {
      limpar();
      try {
        const resposta = await mp.getIssuers({ paymentMethodId: metodo.id, bin });
        emissores = resposta.filter(emissor => idDoEmissor(emissor) !== null);
      } catch (_) {
        throw new EmissorCartaoError('Não foi possível consultar o emissor do cartão. Tente novamente.');
      }
      binConsultado = bin;
      metodoConsultado = metodo.id;
    }
    if (emissores.length === 1) return idDoEmissor(emissores[0]);
    if (emissores.length === 0) {
      throw new EmissorCartaoError('Nenhum emissor foi encontrado para este cartão.');
    }
    if (campo.hidden) {
      const opcaoInicial = document.createElement('option');
      opcaoInicial.value = '';
      opcaoInicial.textContent = 'Selecione o emissor';
      select.appendChild(opcaoInicial);
      for (const emissor of emissores) {
        const opcao = document.createElement('option');
        opcao.value = idDoEmissor(emissor);
        opcao.textContent = emissor.name;
        select.appendChild(opcao);
      }
      campo.hidden = false;
    }
    if (emissores.some(emissor => idDoEmissor(emissor) === select.value)) {
      return select.value;
    }
    select.focus();
    throw new EmissorCartaoError('Selecione o emissor do cartão e toque em pagar.');
  }

  return { obter, limpar };
}
''';
