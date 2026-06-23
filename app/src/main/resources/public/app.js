const state = {
  token: localStorage.getItem('ticketingToken'),
  user: null,
  catalogs: null,
  cart: new Map(),
  qrTimer: null,
  qrTicketId: null
};

const $ = (s) => document.querySelector(s);
const $$ = (s) => [...document.querySelectorAll(s)];
const esc = (v) => String(v ?? '').replace(/[&<>'"]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;',"'":'&#39;','"':'&quot;'}[c]));

async function api(path, options = {}) {
  const headers = {'Content-Type':'application/json', ...(options.headers || {})};
  if (state.token) headers.Authorization = `Bearer ${state.token}`;
  const res = await fetch(path, {...options, headers});
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    if (res.status === 401 && path !== '/api/auth/login') clearSession();
    throw new Error(data.error || `Error HTTP ${res.status}`);
  }
  return data;
}

function notify(message, error = false) {
  const box = $('#toast');
  box.textContent = message;
  box.className = `toast${error ? ' error' : ''}`;
  setTimeout(() => box.classList.add('hidden'), 4500);
}

function formData(form) {
  return Object.fromEntries(new FormData(form).entries());
}

function table(rows, columns, empty = 'No hay datos para mostrar') {
  if (!rows?.length) return `<div class="empty">${esc(empty)}</div>`;
  return `<div class="table-wrap"><table><thead><tr>${columns.map(c => `<th>${esc(c.label)}</th>`).join('')}</tr></thead><tbody>${rows.map(row => `<tr>${columns.map(c => `<td>${c.render ? c.render(row) : esc(row[c.key])}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`;
}

function badge(value) {
  const text = String(value ?? '');
  const cls = ['paga','activa','aceptada','cumplido','verificada'].includes(text) ? 'ok' : ['rechazada','consumida','cancelada','anulada'].includes(text) ? 'bad' : 'warn';
  return `<span class="badge ${cls}">${esc(text)}</span>`;
}

function money(value) {
  return new Intl.NumberFormat('es-UY', {style:'currency', currency:'UYU'}).format(Number(value || 0));
}

function date(value) {
  if (!value) return '';
  return new Date(String(value).replace(' ', 'T')).toLocaleString('es-UY');
}

async function loadCatalogs() {
  state.catalogs = await api('/api/catalogs');
  fillSelects('.countries', state.catalogs.countries, 'id', 'nombre');
  fillSelects('.documentTypes', state.catalogs.documentTypes, 'id', 'nombre');
  fillSelects('.teams', state.catalogs.teams, 'id', 'nombre');
}

function fillSelects(selector, rows, valueKey, labelKey) {
  $$(selector).forEach(select => {
    const previous = select.value;
    select.innerHTML = rows.map(r => `<option value="${esc(r[valueKey])}">${esc(r[labelKey])}</option>`).join('');
    if (previous) select.value = previous;
  });
}

async function restoreSession() {
  await loadCatalogs();
  if (!state.token) return;
  try {
    state.user = await api('/api/me');
    enterApp();
  } catch (_) {
    clearSession();
  }
}

function clearSession() {
  state.token = null;
  state.user = null;
  localStorage.removeItem('ticketingToken');
  $('#authSection').classList.remove('hidden');
  $('#appSection').classList.add('hidden');
  $('#sessionBox').classList.add('hidden');
}

function enterApp() {
  $('#authSection').classList.add('hidden');
  $('#appSection').classList.remove('hidden');
  $('#sessionBox').classList.remove('hidden');
  $('#sessionName').textContent = state.user.name;
  $('#sessionRoles').textContent = state.user.roles.join(' · ');
  buildNav();
  openView(state.user.roles.includes('USUARIO_GENERAL') ? 'events' : state.user.roles.includes('FUNCIONARIO') ? 'validation' : 'admin');
}

function buildNav() {
  const items = [];
  if (state.user.roles.includes('USUARIO_GENERAL')) {
    items.push(['events','Eventos'], ['purchases','Mis compras'], ['tickets','Mis entradas'], ['transfers','Transferencias']);
  }
  items.push(['rankings','Rankings']);
  if (state.user.roles.includes('ADMINISTRADOR')) items.push(['admin','Administración']);
  if (state.user.roles.includes('FUNCIONARIO')) items.push(['validation','Validación']);
  $('#nav').innerHTML = items.map(([id,label]) => `<button data-view="${id}">${label}</button>`).join('');
  $$('#nav button').forEach(btn => btn.addEventListener('click', () => openView(btn.dataset.view)));
}

async function openView(name) {
  if (name !== 'tickets') { clearInterval(state.qrTimer); state.qrTicketId = null; $('#qrBox').classList.add('hidden'); }
  $$('.view').forEach(v => v.classList.add('hidden'));
  $(`#view-${name}`)?.classList.remove('hidden');
  $$('#nav button').forEach(b => b.classList.toggle('active', b.dataset.view === name));
  try {
    if (name === 'events') await loadEvents();
    if (name === 'purchases') await loadPurchases();
    if (name === 'tickets') await loadTickets();
    if (name === 'transfers') await loadTransfers();
    if (name === 'rankings') await loadRankings();
    if (name === 'admin') await loadAdmin();
    if (name === 'validation') await loadAssignments();
  } catch (e) { notify(e.message, true); }
}

async function loadEvents() {
  const rows = await api('/api/events');
  $('#eventsTable').innerHTML = table(rows, [
    {label:'Partido', render:r => `<strong>${esc(r.equipo_local)} vs ${esc(r.equipo_visitante)}</strong><br><span class="muted">${date(r.fecha_hora_inicio)}</span>`},
    {label:'Estadio', render:r => `${esc(r.estadio)}<br><span class="muted">${esc(r.pais)}</span>`},
    {label:'Sector', key:'sector'},
    {label:'Precio', render:r => money(r.costo)},
    {label:'Disponibles', key:'disponibles'},
    {label:'Cantidad', render:r => `<select class="qty" data-id="${r.evento_sector_id}">${[0,1,2,3,4,5].map(n => `<option value="${n}" ${state.cart.get(Number(r.evento_sector_id))===n?'selected':''}>${n}</option>`).join('')}</select>`}
  ]);
  $$('.qty').forEach(s => s.addEventListener('change', () => {
    const id = Number(s.dataset.id), qty = Number(s.value);
    if (qty) state.cart.set(id, qty); else state.cart.delete(id);
    updateCart();
  }));
  updateCart();
}

function updateCart() {
  const total = [...state.cart.values()].reduce((a,b) => a+b, 0);
  $('#cartCount').textContent = `${total} entrada${total === 1 ? '' : 's'} seleccionada${total === 1 ? '' : 's'}`;
  $('#buyBtn').disabled = total < 1 || total > 5;
}

async function createSale() {
  const ids = [];
  for (const [id, qty] of state.cart) for (let i=0; i<qty; i++) ids.push(id);
  if (ids.length < 1 || ids.length > 5) return notify('Debe seleccionar entre 1 y 5 entradas', true);
  try {
    const result = await api('/api/sales', {method:'POST', body:JSON.stringify({eventSectorIds:ids})});
    state.cart.clear();
    notify(`Venta ${result.saleId} creada. Confírmela y simule el pago en Mis compras.`);
    await loadEvents();
  } catch (e) { notify(e.message, true); }
}

async function loadPurchases() {
  const rows = await api('/api/me/purchases');
  $('#purchasesTable').innerHTML = table(rows, [
    {label:'Venta', key:'id'}, {label:'Fecha', render:r=>date(r.fecha)}, {label:'Entradas',key:'cantidad_entradas'},
    {label:'Subtotal',render:r=>money(r.subtotal)}, {label:'Comisión',render:r=>`${money(r.monto_comision)} (${r.porcentaje_comision}%)`},
    {label:'Total',render:r=>`<strong>${money(r.monto_total)}</strong>`}, {label:'Estado',render:r=>badge(r.estado)},
    {label:'Acciones',render:r=>`<div class="actions">${r.estado==='pendiente'?`<button class="small confirm-sale" data-id="${r.id}">Confirmar</button>`:''}${r.estado==='confirmada'?`<button class="small pay-sale" data-id="${r.id}">Simular pago</button>`:''}${['pendiente','confirmada'].includes(r.estado)?`<button class="small danger cancel-sale" data-id="${r.id}">Cancelar</button>`:''}</div>`}
  ]);
  $$('.confirm-sale').forEach(b => b.onclick = () => saleAction(b.dataset.id, 'confirm'));
  $$('.pay-sale').forEach(b => b.onclick = () => saleAction(b.dataset.id, 'pay'));
  $$('.cancel-sale').forEach(b => b.onclick = () => saleAction(b.dataset.id, 'cancel'));
}

async function saleAction(id, action) {
  try { const r=await api(`/api/sales/${id}/${action}`, {method:'POST',body:'{}'}); notify(r.message); await loadPurchases(); }
  catch(e){ notify(e.message,true); }
}

async function loadTickets() {
  const rows = await api('/api/me/tickets');
  $('#ticketsTable').innerHTML = table(rows, [
    {label:'Entrada',render:r=>`#${r.entrada_id}<br><span class="muted">${esc(r.codigo_publico)}</span>`},
    {label:'Evento',render:r=>`${esc(r.evento)}<br><span class="muted">${date(r.fecha_hora_inicio)}</span>`},
    {label:'Ubicación',render:r=>`${esc(r.estadio)} · Sector ${esc(r.sector)}`},
    {label:'Estado',render:r=>`${badge(r.estado)}<br>${badge(r.estado_venta)}`},
    {label:'Transferencias',key:'transferencias_aceptadas'},
    {label:'Acciones',render:r=>r.estado==='activa'&&r.estado_venta==='paga'?`<div class="actions"><button class="small qr" data-id="${r.entrada_id}">Generar QR</button><button class="small transfer" data-id="${r.entrada_id}">Transferir</button></div>`:''}
  ]);
  $$('.qr').forEach(b => b.onclick = () => generateQr(b.dataset.id));
  $$('.transfer').forEach(b => b.onclick = () => transferTicket(b.dataset.id));
}

async function generateQr(id) {
  try {
    const ticketId = Number(id);
    state.qrTicketId = ticketId;
    const r = await api(`/api/tickets/${ticketId}/qr`, {method:'POST',body:'{}'});
    $('#qrBox').classList.remove('hidden');
    $('#qrToken').textContent = r.token;
    let seconds = r.expiresInSeconds;
    clearInterval(state.qrTimer);
    const draw = () => $('#qrCountdown').textContent = seconds > 0
      ? `Vence en ${seconds} segundos. Se regenerará automáticamente mientras esta pantalla permanezca abierta.`
      : 'Regenerando token...';
    draw();
    state.qrTimer = setInterval(async () => {
      seconds--;
      draw();
      if (seconds <= 0) {
        clearInterval(state.qrTimer);
        if (state.qrTicketId === ticketId && !$('#view-tickets').classList.contains('hidden')) {
          await generateQr(ticketId);
        }
      }
    }, 1000);
  } catch(e){ notify(e.message,true); }
}

async function transferTicket(id) {
  const email = prompt('Correo del usuario destinatario:');
  if (!email) return;
  try { const r=await api('/api/transfers',{method:'POST',body:JSON.stringify({ticketId:Number(id),destinationEmail:email})}); notify(r.message); await loadTickets(); }
  catch(e){ notify(e.message,true); }
}

async function loadTransfers() {
  const rows = await api('/api/me/transfers');
  $('#transfersTable').innerHTML = table(rows, [
    {label:'ID',key:'id'}, {label:'Entrada',key:'entrada_id'}, {label:'Evento',render:r=>`${esc(r.evento)} · ${esc(r.sector)}`},
    {label:'Dirección',render:r=>badge(r.direccion)}, {label:'Origen',key:'origen_mail'}, {label:'Destino',key:'destino_mail'},
    {label:'Solicitud',render:r=>date(r.fecha_solicitud)}, {label:'Estado',render:r=>badge(r.estado)},
    {label:'Acciones',render:r=>r.direccion==='recibida'&&r.estado==='pendiente'?`<div class="actions"><button class="small accept-transfer" data-id="${r.id}">Aceptar</button><button class="small danger reject-transfer" data-id="${r.id}">Rechazar</button></div>`:''}
  ]);
  $$('.accept-transfer').forEach(b => b.onclick=()=>transferAction(b.dataset.id,'accept'));
  $$('.reject-transfer').forEach(b => b.onclick=()=>transferAction(b.dataset.id,'reject'));
}

async function transferAction(id, action) {
  try { const r=await api(`/api/transfers/${id}/${action}`,{method:'POST',body:'{}'}); notify(r.message); await loadTransfers(); }
  catch(e){ notify(e.message,true); }
}

async function loadRankings() {
  const [events,buyers]=await Promise.all([api('/api/rankings/events'),api('/api/rankings/buyers')]);
  $('#eventRanking').innerHTML=table(events,[{label:'#',key:'posicion'},{label:'Evento',render:r=>`${esc(r.equipo_local)} vs ${esc(r.equipo_visitante)}`},{label:'Entradas',key:'entradas_vendidas'}]);
  $('#buyerRanking').innerHTML=table(buyers,[{label:'#',key:'posicion'},{label:'Usuario',render:r=>`${esc(r.nombre_completo)}<br><span class="muted">${esc(r.mail)}</span>`},{label:'Entradas',key:'entradas_compradas'}]);
}

async function loadAdmin() {
  const [stadiums,officials,users,compliance]=await Promise.all([api('/api/admin/stadiums'),api('/api/admin/officials'),api('/api/admin/users'),api('/api/admin/compliance')]);
  $('#adminStadiums').innerHTML=table(stadiums,[{label:'ID',key:'id'},{label:'Estadio',key:'nombre'},{label:'País',key:'pais'}]);
  $('#adminOfficials').innerHTML=table(officials,[{label:'ID',key:'id'},{label:'Nombre',key:'nombre_completo'},{label:'Legajo',key:'numero_legajo'}]);
  $('#adminUsers').innerHTML=table(users,[{label:'ID',key:'id'},{label:'Nombre',key:'nombre_completo'},{label:'Correo',key:'mail'},{label:'Verificación',render:r=>badge(r.estado_verificacion)}]);
  $('#complianceTable').innerHTML=table(compliance,[{label:'Funcionario',key:'funcionario'},{label:'Evento',key:'evento'},{label:'Sector',key:'sector'},{label:'Validaciones',key:'validaciones_realizadas'},{label:'Estado',render:r=>badge(r.estado_cumplimiento)}]);
  await loadCatalogs();
}

async function loadAssignments() {
  const rows=await api('/api/official/assignments');
  $('#assignmentsTable').innerHTML=table(rows,[{label:'Evento',key:'evento'},{label:'Fecha',render:r=>date(r.fecha_hora_inicio)},{label:'Estadio',key:'estadio'},{label:'Sector',key:'sector'},{label:'Validaciones',key:'validaciones_realizadas'},{label:'Estado',render:r=>badge(r.estado_cumplimiento)}]);
}

async function submitAdmin(form, path, mapper = x => x) {
  try { const data=mapper(formData(form)); const r=await api(path(data),{method:'POST',body:JSON.stringify(data)}); notify(r.message); form.reset(); await loadAdmin(); }
  catch(e){ notify(e.message,true); }
}

$('#loginForm').addEventListener('submit', async e => {
  e.preventDefault();
  try { const r=await api('/api/auth/login',{method:'POST',body:JSON.stringify(formData(e.target))}); state.token=r.token; state.user=r.user; localStorage.setItem('ticketingToken',state.token); enterApp(); }
  catch(err){ notify(err.message,true); }
});

$$('[data-demo]').forEach(b => b.addEventListener('click', () => {
  const [email,password]=b.dataset.demo.split('|');
  $('#loginForm [name=email]').value=email; $('#loginForm [name=password]').value=password;
}));

$('#registerForm').addEventListener('submit', async e => {
  e.preventDefault();
  const d=formData(e.target);
  d.documentCountryId=Number(d.documentCountryId); d.documentTypeId=Number(d.documentTypeId); d.addressCountryId=Number(d.addressCountryId);
  d.phones=d.phones.split(',').map(x=>x.trim()).filter(Boolean);
  try { const r=await api('/api/auth/register',{method:'POST',body:JSON.stringify(d)}); notify(`${r.message}. Ya puede iniciar sesión.`); e.target.reset(); await loadCatalogs(); }
  catch(err){ notify(err.message,true); }
});

$('#logoutBtn').onclick=async()=>{ try{await api('/api/auth/logout',{method:'POST',body:'{}'});}catch(_){} clearSession(); };
$('#buyBtn').onclick=createSale;
$('#refreshEvents').onclick=loadEvents;
$$('[data-refresh]').forEach(b=>b.onclick=()=>openView(b.dataset.refresh));
$('#refreshAdmin').onclick=loadAdmin;

$('#stadiumForm').onsubmit=e=>{e.preventDefault();submitAdmin(e.target,()=>'/api/admin/stadiums',d=>({...d,countryId:Number(d.countryId)}));};
$('#sectorForm').onsubmit=e=>{e.preventDefault();const id=e.target.stadiumId.value;submitAdmin(e.target,()=>`/api/admin/stadiums/${id}/sectors`,d=>({name:d.name,capacity:Number(d.capacity),cost:Number(d.cost)}));};
$('#eventForm').onsubmit=e=>{e.preventDefault();submitAdmin(e.target,()=>'/api/admin/events',d=>({...d,stadiumId:Number(d.stadiumId),localTeamId:Number(d.localTeamId),visitorTeamId:Number(d.visitorTeamId),start:d.start.length===16?d.start+':00':d.start,end:d.end.length===16?d.end+':00':d.end}));};
$('#enableSectorForm').onsubmit=e=>{e.preventDefault();const id=e.target.eventId.value;submitAdmin(e.target,()=>`/api/admin/events/${id}/sectors`,d=>({sectorId:Number(d.sectorId)}));};
$('#assignmentForm').onsubmit=e=>{e.preventDefault();submitAdmin(e.target,()=>'/api/admin/assignments',d=>({officialId:Number(d.officialId),eventSectorId:Number(d.eventSectorId)}));};
$('#deviceForm').onsubmit=e=>{e.preventDefault();submitAdmin(e.target,()=>'/api/admin/devices',d=>({officialId:Number(d.officialId),identifier:d.identifier}));};
$('#promoteForm').onsubmit=e=>{e.preventDefault();submitAdmin(e.target,()=>'/api/admin/officials/promote',d=>({userId:Number(d.userId),employeeNumber:d.employeeNumber}));};
$('#verificationForm').onsubmit=e=>{e.preventDefault();const id=e.target.userId.value;submitAdmin(e.target,()=>`/api/admin/users/${id}/verification`,d=>({status:d.status}));};
$('#finalizeEventForm').onsubmit=e=>{e.preventDefault();const id=e.target.eventId.value;submitAdmin(e.target,()=>`/api/admin/events/${id}/finalize`,()=>({}));};

$('#validationForm').onsubmit=async e=>{
  e.preventDefault();
  try{const r=await api('/api/validation',{method:'POST',body:JSON.stringify(formData(e.target))});notify(r.message);e.target.token.value='';await loadAssignments();}
  catch(err){notify(err.message,true);}
};

restoreSession().catch(e=>notify(e.message,true));
