const puppeteer = require('puppeteer-core');
const path = require('path');

const BASE = 'http://localhost:8080';
const OUT  = path.join(__dirname, '..', '..', 'docs', 'capturas');

(async () => {
  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: false,
    args: ['--window-size=1400,900', '--no-sandbox'],
    defaultViewport: { width: 1400, height: 900 }
  });
  const page = await browser.newPage();
  await page.goto(BASE, { waitUntil: 'networkidle2' });
  await new Promise(r => setTimeout(r, 800));

  // Click the Pedro demo button (fills form), then submit
  await page.click('[data-demo="pedro@ucu.edu.uy|Pedro123!"]');
  await new Promise(r => setTimeout(r, 200));
  await page.click('#loginForm button');

  // Wait until #appSection is visible (login complete)
  await page.waitForSelector('#appSection:not(.hidden)', { timeout: 10000 });
  await new Promise(r => setTimeout(r, 800));

  // Get token from localStorage
  const pedroToken = await page.evaluate(() => localStorage.getItem('ticketingToken'));
  console.log('Token: ' + (pedroToken ? 'OK (' + pedroToken.length + ' chars)' : 'MISSING'));

  // Go to Mis entradas tab
  const ticketsBtn = await page.$('[data-view="tickets"]');
  if (ticketsBtn) await ticketsBtn.click();
  await new Promise(r => setTimeout(r, 1200));

  // Get tickets from API
  const tickets = await page.evaluate(async (base, tok) => {
    const r = await fetch(base + '/api/me/tickets', {
      headers: { Authorization: 'Bearer ' + tok }
    });
    return r.json();
  }, BASE, pedroToken);

  const ticketList = Array.isArray(tickets) ? tickets : [];
  ticketList.forEach(t => console.log('  id=' + t.entrada_id + ' ' + t.estado + '/' + t.estado_venta));

  let active = ticketList.find(t => t.estado === 'activa' && t.estado_venta === 'paga');

  if (!active) {
    console.log('Comprando entrada nueva...');
    // Get available event sectors
    const events = await page.evaluate(async (base) => {
      const r = await fetch(base + '/api/events');
      return r.json();
    }, BASE);
    const evList = Array.isArray(events) ? events : [];
    const esId = evList.length > 0 ? evList[0].evento_sector_id : 1;

    const sale = await page.evaluate(async (base, tok, esId) => {
      const r = await fetch(base + '/api/sales', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + tok },
        body: JSON.stringify({ eventSectorIds: [esId] })
      });
      return r.json();
    }, BASE, pedroToken, esId);
    console.log('Venta: ' + JSON.stringify(sale));

    if (sale.saleId) {
      await page.evaluate(async (base, tok, id) => {
        await fetch(base + '/api/sales/' + id + '/confirm', { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + tok }, body: '{}' });
        await fetch(base + '/api/sales/' + id + '/pay',     { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + tok }, body: '{}' });
      }, BASE, pedroToken, sale.saleId);
      const t2 = await page.evaluate(async (base, tok) => {
        return (await fetch(base + '/api/me/tickets', { headers: { Authorization: 'Bearer ' + tok } })).json();
      }, BASE, pedroToken);
      active = (Array.isArray(t2) ? t2 : []).find(t => t.estado === 'activa' && t.estado_venta === 'paga');
    }
  }

  if (!active) { console.log('No se encontró entrada activa'); await browser.close(); return; }
  console.log('Usando entrada: ' + active.entrada_id);

  // Generate QR
  const seg = 'qr';
  const qrResult = await page.evaluate(async (base, id, seg, tok) => {
    const r = await fetch(base + '/api/tickets/' + id + '/' + seg, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + tok },
      body: '{}'
    });
    return r.json();
  }, BASE, active.entrada_id, seg, pedroToken);

  if (!qrResult.token) { console.log('Error QR: ' + JSON.stringify(qrResult)); await browser.close(); return; }
  console.log('Token QR: ' + qrResult.token.substring(0, 20) + '...');

  // Refresh tickets view and inject QR
  if (ticketsBtn) await ticketsBtn.click();
  await new Promise(r => setTimeout(r, 1000));

  await page.evaluate((tok, secs) => {
    const box = document.getElementById('qrBox');
    const tokenEl = document.getElementById('qrToken');
    const countdown = document.getElementById('qrCountdown');
    if (box) box.classList.remove('hidden');
    if (tokenEl) tokenEl.textContent = tok;
    if (countdown) countdown.textContent = 'Vence en ' + secs + ' segundos. Se regenerará automáticamente.';
    if (box) box.scrollIntoView({ behavior: 'instant', block: 'start' });
  }, qrResult.token, qrResult.expiresInSeconds || 30);

  await new Promise(r => setTimeout(r, 500));
  await page.screenshot({ path: path.join(OUT, '07_token_qr_generado.png'), fullPage: false });
  console.log('✅ Captura 07_token_qr_generado.png guardada');

  await browser.close();
})().catch(err => { console.error(err); process.exit(1); });
