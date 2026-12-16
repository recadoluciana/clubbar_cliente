// Diagnóstico temporário, restrito ao site de desenvolvimento.
// Não lê nem conserva URLs completas, corpos, cabeçalhos ou dados do cartão.
(function (win) {
  'use strict';
  if (win.location.hostname !== 'dev-app.clubbar.com.br') return;

  let restore = null;
  function etapa(value) {
    try {
      const url = new URL(value, win.location.href);
      if (url.hostname !== 'api.mercadopago.com') return null;
      const path = url.pathname.toLowerCase();
      if (!path.includes('applepay')) return null;
      if (path.includes('session')) return 'sessao';
      if (path.includes('token')) return 'tokenizacao';
    } catch (_) {}
    return null;
  }
  function registrar(fase, status) {
    const numero = Number.isInteger(status) && status >= 100 && status <= 599 ? status : 0;
    win.dispatchEvent(new CustomEvent('clubbar-apple-pay-diagnostico', {
      detail: fase + ':' + numero
    }));
  }
  win.clubbarApplePayIniciarDiagnostico = function () {
    if (restore) return;
    const originalFetch = win.fetch;
    const originalOpen = win.XMLHttpRequest.prototype.open;
    const originalSend = win.XMLHttpRequest.prototype.send;
    const xhrFases = new WeakMap();
    const wrappedFetch = function (input) {
      const fase = etapa(typeof input === 'string' ? input : input && input.url);
      const result = originalFetch.apply(this, arguments);
      if (!fase) return result;
      return result.then(function (response) {
        registrar(fase, response.status);
        return response;
      }, function (error) {
        registrar(fase, 0);
        throw error;
      });
    };
    const wrappedOpen = function (method, url) {
      xhrFases.set(this, etapa(url));
      return originalOpen.apply(this, arguments);
    };
    const wrappedSend = function () {
      const fase = xhrFases.get(this);
      if (fase) this.addEventListener('loadend', function () { registrar(fase, this.status); }, { once: true });
      return originalSend.apply(this, arguments);
    };
    win.fetch = wrappedFetch;
    win.XMLHttpRequest.prototype.open = wrappedOpen;
    win.XMLHttpRequest.prototype.send = wrappedSend;
    restore = function () {
      if (win.fetch === wrappedFetch) win.fetch = originalFetch;
      if (win.XMLHttpRequest.prototype.open === wrappedOpen) win.XMLHttpRequest.prototype.open = originalOpen;
      if (win.XMLHttpRequest.prototype.send === wrappedSend) win.XMLHttpRequest.prototype.send = originalSend;
    };
  };
  win.clubbarApplePayEncerrarDiagnostico = function () {
    if (restore) restore();
    restore = null;
  };
})(window);
