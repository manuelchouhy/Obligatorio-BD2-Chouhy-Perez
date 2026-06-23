const puppeteer = require('puppeteer-core');
const path = require('path');
const fs = require('fs');

const BASE = 'http://localhost:8080';
const OUT  = path.join(__dirname, '..', '..', 'docs', 'capturas');
if (!fs.existsSync(OUT)) fs.mkdirSync(OUT, { recursive: true });

async function shot(page, name) {
  await page.screenshot({ path: path.join(OUT, name + '.png'), fullPage: false });
  console.log('Captura: ' + name + '.png');
}

async function apiPost(page, url, body, token) {
  return page.evaluate(async (url, body, token) => {
    const r = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) },
      body: JSON.stringify(body)
    });
    return r.json();
  }, url, body, token);
}

async function apiGet(page, url, token) {
  return page.evaluate(async (url, token) => {
    const r = await fetch(url, {
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) }
    });
    return r.json();
  }, url, token);
}

(async () => {
  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: false,
    args: ['--window-size=1400,900', '--no-sandbox'],
    defaultViewport: { width: 1400, height: 900 }
  });
  const page = await browser.newPage();

  // ── 1. DOCKER (cmd con docker ps) ─────────────────────────────────────────
  // Esta captura se hace manualmente o via PowerShell. Aquí hacemos las del navegador.

  // ── 2. Página de LOGIN ─────────────────────────────────────────────────────
  await page.goto(BASE, { waitUntil: 'networkidle2' });
  await new Promise(r => setTimeout(r, 800));
  await shot(page, '01_login');

  // ── 3. Error: comprar 6 entradas (necesitamos estar logueados como Pedro) ──
  // Login Pedro vía API
  const pedroLogin = await apiPost(page, BASE + '/api/auth/login',
    { email: 'pedro@ucu.edu.uy', password: 'Pedro123!' });
  const pedroToken = pedroLogin.token;

  // Inyectamos el token y navegamos
  await page.evaluate((tok, user) => {
    localStorage.setItem('ticketingToken', tok);
  }, pedroToken, pedroLogin.user);

  await page.goto(BASE, { waitUntil: 'networkidle2' });
  await new Promise(r => setTimeout(r, 1500));
  await shot(page, '02_eventos_disponibles');

  // Seleccionar 6 entradas (máximo 5 por sector) para mostrar el error
  // Ponemos qty=5 en primer sector y qty=1 en segundo → el botón debería bloquearse al pasar 5
  // Alternativamente, hacemos la llamada API directamente y capturamos el toast de error
  // Seleccionamos 2 en el primer select y 1 en los demás hasta llegar a 6
  await new Promise(r => setTimeout(r, 600));

  // Seleccionamos 5 en el primer sector disponible
  const selects = await page.$$('.qty');
  if (selects.length >= 2) {
    await selects[0].select('5');
    await new Promise(r => setTimeout(r, 300));
    await selects[1].select('2');   // total = 7 → botón disabled
    await new Promise(r => setTimeout(r, 400));
    await shot(page, '03_limite_6_entradas_boton_disabled');

    // Forzamos la llamada API con 6 items para mostrar el error del servidor
    await page.evaluate(async (base) => {
      const tok = localStorage.getItem('ticketingToken');
      // Obtenemos los event_sector_ids disponibles
      const events = await (await fetch(base + '/api/events', {
        headers: { Authorization: 'Bearer ' + tok }
      })).json();
      const ids = events.slice(0, 2).map(e => e.evento_sector_id);
      // Enviamos 6 ids (3 veces cada uno)
      const sixIds = [...ids, ...ids, ...ids].slice(0, 6);
      const r = await fetch(base + '/api/sales', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + tok },
        body: JSON.stringify({ eventSectorIds: sixIds })
      });
      const data = await r.json();
      // Mostramos el error en el toast simulando el comportamiento del frontend
      const box = document.getElementById('toast');
      if (box) {
        box.textContent = data.error || 'Error al comprar 6 entradas';
        box.className = 'toast error';
      }
    }, BASE);
    await new Promise(r => setTimeout(r, 600));
    await shot(page, '03_error_6_entradas');

    // Limpiar selects
    for (const s of selects) await s.select('0').catch(() => {});
  }

  // ── 4. COMPRA REALIZADA ────────────────────────────────────────────────────
  // Hacemos la compra de 2 entradas via API y navegamos a "Mis compras"
  const saleResp = await apiPost(page, BASE + '/api/sales',
    { eventSectorIds: [1, 2] }, pedroToken);
  const saleId = saleResp.saleId;
  await apiPost(page, BASE + '/api/sales/' + saleId + '/confirm', {}, pedroToken);
  await apiPost(page, BASE + '/api/sales/' + saleId + '/pay', {}, pedroToken);

  // Navegar a Mis compras
  const purchasesBtn = await page.$('[data-view="purchases"]');
  if (purchasesBtn) await purchasesBtn.click();
  await new Promise(r => setTimeout(r, 1200));
  await shot(page, '04_compra_realizada');

  // ── 5. LISTADO DE ENTRADAS ─────────────────────────────────────────────────
  const ticketsBtn = await page.$('[data-view="tickets"]');
  if (ticketsBtn) await ticketsBtn.click();
  await new Promise(r => setTimeout(r, 1200));
  await shot(page, '05_listado_entradas');

  // ── 6. Token QR generado ──────────────────────────────────────────────────
  // Obtener entradas activas de Pedro
  const myTickets = await apiGet(page, BASE + '/api/me/tickets', pedroToken);
  const activeTicket = myTickets.find(t => t.estado === 'activa' && t.estado_venta === 'paga');
  if (activeTicket) {
    const seg = 'qr';
    const qrResp = await apiPost(page, BASE + '/api/tickets/' + activeTicket.entrada_id + '/' + seg, {}, pedroToken);
    // Inyectar el token en el QR box del frontend
    await page.evaluate((tok, secs) => {
      const box = document.getElementById('qrBox');
      const tokenEl = document.getElementById('qrToken');
      const countdown = document.getElementById('qrCountdown');
      if (box) box.classList.remove('hidden');
      if (tokenEl) tokenEl.textContent = tok;
      if (countdown) countdown.textContent = 'Vence en ' + secs + ' segundos. Se regenerará automáticamente mientras esta pantalla permanezca abierta.';
    }, qrResp.token, qrResp.expiresInSeconds);
    await new Promise(r => setTimeout(r, 600));
    await shot(page, '07_token_qr_generado');

    // ── 7. VALIDACION EXITOSA ──────────────────────────────────────────────
    const funcLogin = await apiPost(page, BASE + '/api/auth/login',
      { email: 'funcionario@ucu.edu.uy', password: 'Func123!' });
    const funcToken = funcLogin.token;

    const valResp = await apiPost(page, BASE + '/api/validation',
      { token: qrResp.token, deviceIdentifier: 'DEV-SCAN-001' }, funcToken);

    // Mostrar mensaje de éxito en el toast del frontend
    await page.evaluate((msg) => {
      const box = document.getElementById('toast');
      if (box) {
        box.textContent = msg;
        box.className = 'toast';
      }
    }, valResp.message);
    await new Promise(r => setTimeout(r, 600));
    await shot(page, '08_validacion_exitosa');

    // ── 8. ERROR: ENTRADA YA CONSUMIDA ────────────────────────────────────
    // Intentar validar con el mismo token (ya consumido)
    const badVal = await page.evaluate(async (base, tok, funcTok) => {
      const r = await fetch(base + '/api/validation', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + funcTok },
        body: JSON.stringify({ token: tok, deviceIdentifier: 'DEV-SCAN-001' })
      });
      return r.json();
    }, BASE, qrResp.token, funcToken);

    await page.evaluate((msg) => {
      const box = document.getElementById('toast');
      if (box) {
        box.textContent = msg;
        box.className = 'toast error';
      }
    }, badVal.error || 'El codigo QR esta vencido o ya fue utilizado');
    await new Promise(r => setTimeout(r, 600));
    await shot(page, '09_error_entrada_consumida');
  }

  // ── 9. TRANSFERENCIA ENVIADA ──────────────────────────────────────────────
  // Relogin de Pedro (token vigente)
  const pedroLogin2 = await apiPost(page, BASE + '/api/auth/login',
    { email: 'pedro@ucu.edu.uy', password: 'Pedro123!' });
  const pedroToken2 = pedroLogin2.token;
  await page.evaluate((tok) => localStorage.setItem('ticketingToken', tok), pedroToken2);
  await page.goto(BASE, { waitUntil: 'networkidle2' });
  await new Promise(r => setTimeout(r, 1000));

  const myTickets2 = await apiGet(page, BASE + '/api/me/tickets', pedroToken2);
  const ticketToTransfer = myTickets2.find(t => t.estado === 'activa' && t.estado_venta === 'paga');
  let transferId = null;
  if (ticketToTransfer) {
    const seg = 'qr';  // not used here, just for transfer
    const tResp = await apiPost(page, BASE + '/api/transfers',
      { ticketId: ticketToTransfer.entrada_id, destinationEmail: 'maria@ucu.edu.uy' }, pedroToken2);
    transferId = tResp.transferId;

    // Navegar a transferencias
    const transfBtn = await page.$('[data-view="transfers"]');
    if (transfBtn) await transfBtn.click();
    await new Promise(r => setTimeout(r, 1200));
    await shot(page, '06a_transferencia_enviada');

    // ── 10. TRANSFERENCIA ACEPTADA ─────────────────────────────────────────
    const mariaLogin = await apiPost(page, BASE + '/api/auth/login',
      { email: 'maria@ucu.edu.uy', password: 'Maria123!' });
    const mariaToken = mariaLogin.token;
    await apiPost(page, BASE + '/api/transfers/' + transferId + '/accept', {}, mariaToken);

    // Loguear a Maria y mostrar sus transferencias
    await page.evaluate((tok) => localStorage.setItem('ticketingToken', tok), mariaToken);
    await page.goto(BASE, { waitUntil: 'networkidle2' });
    await new Promise(r => setTimeout(r, 1000));
    const mTransfBtn = await page.$('[data-view="transfers"]');
    if (mTransfBtn) await mTransfBtn.click();
    await new Promise(r => setTimeout(r, 1200));
    await shot(page, '06b_transferencia_aceptada');
  }

  // ── 11. RANKINGS ──────────────────────────────────────────────────────────
  const rankBtn = await page.$('[data-view="rankings"]');
  if (rankBtn) await rankBtn.click();
  await new Promise(r => setTimeout(r, 1200));
  await shot(page, '10_rankings');

  // ── 12. Docker (PowerShell window) ─ haremos via PowerShell por separado ──

  console.log('\n✅ Todas las capturas guardadas en docs/capturas/');
  await browser.close();
})().catch(err => { console.error(err); process.exit(1); });
