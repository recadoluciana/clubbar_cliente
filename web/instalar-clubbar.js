(() => {
  const ua = navigator.userAgent;
  const ios = /iPhone|iPad|iPod/.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  const android = /Android/i.test(ua);
  const incorporado = /Instagram|FBAN|FBAV|WhatsApp/i.test(ua);
  const chave = 'clubbar_instalacao_adiada_ate';
  let convite = null;
  let exibido = false;

  function instalado() {
    return window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;
  }

  function adiado() {
    try { return Number(localStorage.getItem(chave) || 0) > Date.now(); } catch (_) { return false; }
  }

  function adiar() {
    try { localStorage.setItem(chave, String(Date.now() + 7 * 24 * 60 * 60 * 1000)); } catch (_) {}
  }

  function mostrar() {
    if (exibido || instalado() || adiado() || location.search || location.hash || (!ios && !(android && convite))) return;
    exibido = true;
    const painel = document.createElement('section');
    painel.setAttribute('role', 'dialog');
    painel.setAttribute('aria-label', 'Adicionar Clubbar à tela inicial');
    painel.style.cssText = 'position:fixed;z-index:2147483647;bottom:16px;left:50%;transform:translateX(-50%);width:min(400px,calc(100% - 32px));box-sizing:border-box;background:#fff;color:#181818;border-radius:20px;padding:20px;box-shadow:0 8px 32px #0004;font:15px/1.45 system-ui,sans-serif';
    const descricao = ios
      ? (incorporado ? 'Abra esta página no Safari. Depois toque em Compartilhar e escolha Adicionar à Tela de Início.' : 'Toque em Compartilhar no Safari e escolha Adicionar à Tela de Início.')
      : 'Tenha acesso rápido ao Clubbar direto pela tela inicial do seu celular.';
    painel.innerHTML = '<div style="display:flex;gap:12px;align-items:center"><img src="icons/clubbar-192.png" alt="" width="48" height="48" style="border-radius:12px"><div><small style="color:#666">ACESSO RÁPIDO</small><br><strong>Adicionar Clubbar à tela inicial</strong></div></div><p></p><div style="display:flex;gap:8px;justify-content:flex-end"><button type="button" data-acao="adiar">Agora não</button><button type="button" data-acao="instalar"></button></div>';
    painel.querySelector('p').textContent = descricao;
    const botoes = painel.querySelectorAll('button');
    botoes.forEach((botao) => { botao.style.cssText = 'border:0;border-radius:10px;padding:10px 16px;font:600 14px system-ui;cursor:pointer'; });
    const instalar = painel.querySelector('[data-acao="instalar"]');
    instalar.textContent = ios ? 'Entendi' : 'Instalar';
    instalar.style.background = '#ffc107';
    painel.querySelector('[data-acao="adiar"]').onclick = () => { adiar(); painel.remove(); };
    instalar.onclick = async () => {
      if (ios) { adiar(); painel.remove(); return; }
      const evento = convite;
      convite = null;
      painel.remove();
      if (evento) { await evento.prompt(); await evento.userChoice; }
      adiar();
    };
    document.body.appendChild(painel);
  }

  window.addEventListener('beforeinstallprompt', (evento) => {
    evento.preventDefault();
    convite = evento;
    setTimeout(mostrar, 8000);
  });
  window.addEventListener('appinstalled', () => { convite = null; });
  if (ios) setTimeout(mostrar, 8000);
})();
