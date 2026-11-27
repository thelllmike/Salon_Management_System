/* @ds-bundle: {"format": 4, "namespace": "SalonMarian", "components": [{"name": "Prototype"}, {"name": "LoginScreen"}, {"name": "DashboardScreen"}, {"name": "AppointmentsScreen"}, {"name": "CustomersScreen"}, {"name": "ConsultationScreen"}, {"name": "CheckoutScreen"}, {"name": "StaffScreen"}, {"name": "PayrollScreen"}, {"name": "ServicesScreen"}, {"name": "InventoryScreen"}, {"name": "PromotionsScreen"}, {"name": "MessagesScreen"}, {"name": "ReportsScreen"}, {"name": "SettingsScreen"}, {"name": "TherapistPhone"}, {"name": "Button"}, {"name": "TextField"}, {"name": "Controls"}, {"name": "StatusChip"}, {"name": "StatTile"}, {"name": "InfoBar"}, {"name": "Dialog"}, {"name": "DataTable"}, {"name": "NavRail"}, {"name": "ArchitectureDiagram"}, {"name": "WorkflowDiagram"}, {"name": "DataModelDiagram"}]} */
/* Salon Marian UI mockups. All people, prices and figures are SAMPLE data. */
(function () {
'use strict';

/* ---------- icons ---------- */
const I = {
  dashboard:'<rect x="2" y="2" width="5" height="6" rx="1"/><rect x="9" y="2" width="5" height="4" rx="1"/><rect x="2" y="10" width="5" height="4" rx="1"/><rect x="9" y="8" width="5" height="6" rx="1"/>',
  calendar:'<rect x="2" y="3" width="12" height="11" rx="1"/><path d="M2 6.5h12M5 1.5v3M11 1.5v3"/>',
  people:'<circle cx="6" cy="5.5" r="2.5"/><path d="M1.5 14c.5-2.6 2.3-4 4.5-4s4 1.4 4.5 4"/><circle cx="11.5" cy="5" r="2"/><path d="M12 9.5c1.6.3 2.6 1.6 3 3.5"/>',
  user:'<circle cx="8" cy="5.5" r="3"/><path d="M2 14.5c.8-3 3.2-4.5 6-4.5s5.2 1.5 6 4.5"/>',
  clipboard:'<rect x="3" y="2.5" width="10" height="12" rx="1"/><path d="M6 2.5h4v2H6zM5.5 8h5M5.5 11h5"/>',
  money:'<rect x="1.5" y="4" width="13" height="8" rx="1"/><circle cx="8" cy="8" r="1.8"/>',
  badge:'<rect x="2" y="3" width="12" height="11" rx="1"/><path d="M6 1.5h4v3H6z"/><circle cx="8" cy="8" r="1.6"/><path d="M5.5 12c.4-1.4 1.4-2 2.5-2s2.1.6 2.5 2"/>',
  wallet:'<path d="M2 4.5h10.5a1.5 1.5 0 011.5 1.5v6.5a1 1 0 01-1 1H3a1 1 0 01-1-1v-9a1 1 0 011-1h8v2"/><circle cx="11" cy="9.5" r=".8"/>',
  scissors:'<circle cx="4" cy="4" r="2"/><circle cx="4" cy="12" r="2"/><path d="M5.5 5.3L14 12M5.5 10.7L14 4"/>',
  box:'<path d="M8 1.5l6 3v7l-6 3-6-3v-7z M2 4.5l6 3 6-3 M8 7.5v7"/>',
  gift:'<path d="M2.5 7h11v7h-11zM1.5 4.5h13V7h-13zM8 4.5V14M8 4.5C6 4.5 4.5 3.8 4.5 2.8S6 1.5 8 4.5c2-3 3.5-2.700 3.5-1.7S10 4.500 8 4.500"/>',
  message:'<path d="M2 3h12v8.500H7L3.500 14v-2.500H2z M5 6h6M5 8.500h4"/>',
  chart:'<path d="M2 14V2M2 14h12M5 11V8M8 11V5M11 11V7"/>',
  settings:'<circle cx="8" cy="8" r="2.2"/><path d="M8 1.500v2M8 12.500v2M1.500 8h2M12.500 8h2M3.400 3.400l1.400 1.400M11.200 11.200l1.400 1.400M3.400 12.600l1.400-1.400M11.200 4.800l1.400-1.400"/>',
  warning:'<path d="M8 1.800L15 14H1z M8 6v4M8 12v.2"/>',
  check:'<path d="M3 8.500l3 3 7-7"/>',
  clock:'<circle cx="8" cy="8" r="6"/><path d="M8 4.500V8l2.500 1.500"/>',
  search:'<circle cx="7" cy="7" r="4.500"/><path d="M10.500 10.500L14 14"/>',
  plus:'<path d="M8 3v10M3 8h10"/>',
  x:'<path d="M4 4l8 8M12 4l-8 8"/>',
  phone:'<path d="M3 2h3l1.500 3.500-2 1.500c1 2 2.500 3.500 4.500 4.500l1.500-2L15 11v3c-7 .5-13-5.500-12-12z"/>',
  lock:'<rect x="3" y="7" width="10" height="7" rx="1.500"/><path d="M5 7V5a3 3 0 016 0v2"/>',
  mail:'<rect x="1.500" y="3" width="13" height="10" rx="1.500"/><path d="M2 4l6 5 6-5"/>',
  out:'<path d="M6 2H3v12h3M10 5l3 3-3 3M13 8H6"/>',
  up:'<path d="M2 11l4-4 3 3 5-5M10 5h4v4"/>'
};
const ico = (k, s) => `<svg class="i" viewBox="0 0 16 16" aria-hidden="true"${s ? ` style="width:${s}px;height:${s}px"` : ''}>${I[k] || ''}</svg>`;

/* ---------- helpers ---------- */
const rs = n => (n < 0 ? '- ' : '') + 'Rs. ' + Math.abs(Math.round(n)).toLocaleString('en-US');
const n0 = n => Math.round(n).toLocaleString('en-US');
const sum = (a, f) => a.reduce((t, x, i) => t + f(x, i), 0);
const chip = (label, tone) => `<span class="chip tone-${tone || TONE[label] || 'plain'}">${label}</span>`;
const btn = (label, o = {}) => `<button class="btn${o.filled ? ' filled' : ''}${o.sm ? ' sm' : ''}"${o.act ? ` data-act="${o.act}"` : ''}${o.arg != null ? ` data-arg="${o.arg}"` : ''}${o.disabled ? ' disabled' : ''}>${o.icon ? ico(o.icon) : ''}${label}</button>`;
const stat = (label, value, sub, icon, tone) => `<div class="card stat"><div class="top"><span class="muted">${label}</span><span class="tint tone-${tone}">${ico(icon, 20)}</span></div><div class="val">${value}</div><div class="cap">${sub || '&nbsp;'}</div></div>`;
const field = (label, value, o = {}) => `<label class="field${o.wide ? ' wide' : ''}"><span>${label}</span><span class="input">${o.options ? `<select>${o.options.map(v => `<option${v === value ? ' selected' : ''}>${v}</option>`).join('')}</select>` : o.area ? `<textarea rows="2">${value}</textarea>` : `<input value="${value}">`}</span></label>`;
const table = (head, rows, foot) => `<table class="tbl"><thead><tr>${head.map(h => `<th${h[0] === '>' ? ' class="num"' : ''}>${h.replace(/^>/, '')}</th>`).join('')}</tr></thead><tbody>${rows.map(r => `<tr>${r.map((c, i) => `<td${head[i][0] === '>' ? ' class="num"' : ''}>${c}</td>`).join('')}</tr>`).join('')}</tbody>${foot ? `<tfoot><tr>${foot.map((c, i) => `<td${head[i][0] === '>' ? ' class="num"' : ''}>${c}</td>`).join('')}</tr></tfoot>` : ''}</table>`;
const tabs = (key, list, cur) => `<div class="tabs" role="tablist">${list.map(t => `<button role="tab" aria-selected="${t === cur}" class="${t === cur ? 'on' : ''}" data-act="set" data-arg="${key}|${t}">${t}</button>`).join('')}</div>`;
const picks = (key, list, cur) => `<div class="row">${list.map(t => `<button class="pick${t === cur ? ' on' : ''}" aria-pressed="${t === cur}" data-act="set" data-arg="${key}|${t}">${t}</button>`).join('')}</div>`;
const header = (title, actions) => `<div class="ph"><h2>${title}</h2><div class="row">${actions || ''}</div></div>`;
const info = (tone, title, text) => `<div class="infobar tone-${tone}"><b>${title}</b><span>${text}</span></div>`;
const sw = (key, on, label) => `<button class="switch" role="switch" aria-checked="${!!on}" aria-label="${label}" data-act="toggle" data-arg="${key}"></button>`;

const TONE = { Completed:'success', Paid:'success', Active:'success', Present:'success', 'In stock':'success', Delivered:'success', Approved:'success',
  'In progress':'violet', Package:'violet', Confirmed:'info', Booked:'info', Arrived:'info', Sent:'info', Scheduled:'info',
  Late:'warning', Low:'warning', Partial:'warning', Draft:'warning', 'Expiring':'warning', Queued:'warning',
  Failed:'error', Cancelled:'error', 'No-show':'error', Conflict:'error', Expired:'plain', Leave:'plain' };

/* ---------- sample data ---------- */
const STAFF = [
  { id:'SM-E01', name:'Nadeesha', full:'Nadeesha Perera', role:'Senior Stylist', phone:'077 000 0101', joined:'04 Jan 2021', basic:45000, rate:10, allow:5000, ded:0, inT:'08:52', outT:'-', att:'Present', days:23, late:1, leave:1, absent:0, ot:'6 h',
    com:{ 'Keratin':21600, 'Straightening':17700, 'Hair colour':12000, 'Cut & style':1000 } },
  { id:'SM-E02', name:'Tharushi', full:'Tharushi Fernando', role:'Hair Stylist', phone:'077 000 0102', joined:'15 Mar 2022', basic:38000, rate:10, allow:4000, ded:1500, inT:'08:58', outT:'-', att:'Present', days:22, late:2, leave:1, absent:1, ot:'3 h',
    com:{ 'Keratin':14400, 'Straightening':5700, 'Hair colour':10500, 'Cut & style':8000 } },
  { id:'SM-E03', name:'Ishani', full:'Ishani Silva', role:'Beauty Therapist', phone:'077 000 0103', joined:'02 Aug 2022', basic:40000, rate:10, allow:4000, ded:0, inT:'09:05', outT:'-', att:'Present', days:24, late:0, leave:0, absent:0, ot:'2 h',
    com:{ 'Vitamin C facial':20350, 'Oil massage':3900, 'Radiance Package':1300 } },
  { id:'SM-E04', name:'Kavindi', full:'Kavindi Jayasekara', role:'Receptionist', phone:'077 000 0104', joined:'10 Jun 2023', basic:35000, rate:0, allow:2000, ded:0, inT:'08:45', outT:'-', att:'Present', days:24, late:0, leave:0, absent:0, ot:'0 h', com:{} },
  { id:'SM-E05', name:'Rashmi', full:'Rashmi Dias', role:'Junior Assistant', phone:'077 000 0105', joined:'01 Feb 2025', basic:30000, rate:5, allow:2000, ded:1000, inT:'09:22', outT:'-', att:'Late', days:22, late:4, leave:1, absent:1, ot:'4 h',
    com:{ 'Keratin':2000, 'Straightening':6000, 'Hair colour':1500, 'Cut & style':2500 } }
];
const commission = e => Object.values(e.com).reduce((a, b) => a + b, 0);
const netPay = e => e.basic + commission(e) + e.allow - e.ded;

/* stock: cost is per usage unit */
const STOCK = [
  { k:'ker', name:'Keratin product', brand:'Brand A', cat:'Hair treatment', sup:'Supplier A', unit:'ml', cost:10, qty:2400, min:1000, exp:'Aug 2027', batch:'KR-0412' },
  { k:'sha', name:'Salon shampoo', brand:'Brand A', cat:'Hair care', sup:'Supplier A', unit:'ml', cost:5, qty:6500, min:2000, exp:'Mar 2028', batch:'SH-1180' },
  { k:'con', name:'Conditioner', brand:'Brand A', cat:'Hair care', sup:'Supplier A', unit:'ml', cost:4, qty:1800, min:2000, exp:'Jan 2028', batch:'CN-0937' },
  { k:'str', name:'Straightening cream', brand:'Brand B', cat:'Hair treatment', sup:'Supplier B', unit:'ml', cost:12, qty:1350, min:600, exp:'May 2027', batch:'ST-0221' },
  { k:'col', name:'Hair colour tube', brand:'Brand B', cat:'Colour', sup:'Supplier B', unit:'tube', cost:700, qty:7, min:10, exp:'Oct 2027', batch:'HC-5510' },
  { k:'dev', name:'Developer 6%', brand:'Brand B', cat:'Colour', sup:'Supplier B', unit:'ml', cost:2.5, qty:1900, min:1000, exp:'15 Dec 2026', batch:'DV-0078' },
  { k:'ser', name:'Vitamin C serum', brand:'Brand C', cat:'Skin', sup:'Supplier C', unit:'ml', cost:60, qty:90, min:150, exp:'Jun 2027', batch:'VC-0316' },
  { k:'fac', name:'Facial kit', brand:'Brand C', cat:'Skin', sup:'Supplier C', unit:'set', cost:380, qty:34, min:15, exp:'Sep 2027', batch:'FK-0090' },
  { k:'oil', name:'Massage oil', brand:'Brand C', cat:'Body', sup:'Supplier C', unit:'ml', cost:4, qty:2100, min:800, exp:'Feb 2028', batch:'MO-0654' },
  { k:'sty', name:'Styling serum', brand:'Brand A', cat:'Hair care', sup:'Supplier A', unit:'ml', cost:10, qty:420, min:150, exp:'Nov 2027', batch:'SS-0102' },
  { k:'csm', name:'Consumables set', brand:'-', cat:'Consumables', sup:'Supplier A', unit:'set', cost:150, qty:48, min:20, exp:'-', batch:'-' }
];
const P = k => STOCK.find(s => s.k === k);
const isLow = s => s.qty <= s.min;

const SERVICES = [
  { name:'Keratin Treatment', cat:'Hair', price:10000, mins:180, recipe:[['ker',100],['sha',50],['con',50],['csm',1]], month:38 },
  { name:'Hair Straightening', cat:'Hair', price:14000, mins:120, recipe:[['str',150],['sha',60],['con',50],['csm',2]], month:21 },
  { name:'Hair Colour', cat:'Hair', price:7500, mins:120, recipe:[['col',2],['dev',100],['sha',40]], month:32 },
  { name:'Vitamin C Facial', cat:'Skin', price:5500, mins:75, recipe:[['ser',10],['fac',1]], month:37 },
  { name:'Hair Cut & Style', cat:'Hair', price:2500, mins:45, recipe:[['sha',30],['sty',7]], month:46 },
  { name:'Oil Massage', cat:'Body', price:3000, mins:60, recipe:[['oil',105]], month:13 }
];
const recipeCost = s => sum(s.recipe, r => P(r[0]).cost * r[1]);

const BILLS = [
  { no:'INV-1127-01', cust:'Customer A', svc:'Keratin Treatment', total:10000, adv:3000, paid:7000, method:'Card', staff:'Nadeesha, Tharushi', com:1000 },
  { no:'INV-1127-02', cust:'Customer B', svc:'Vitamin C Facial', total:5500, adv:0, paid:5500, method:'Cash', staff:'Ishani', com:550 },
  { no:'INV-1127-03', cust:'Customer C', svc:'Hair Cut & Style', total:2500, adv:0, paid:2500, method:'Cash', staff:'Tharushi', com:250 },
  { no:'INV-1127-04', cust:'Customer D', svc:'Hair Colour', total:7500, adv:0, paid:5000, method:'Bank', staff:'Nadeesha', com:750 }
];
const DAY = { sales:sum(BILLS, b => b.total), received:sum(BILLS, b => b.paid), adv:sum(BILLS, b => b.adv),
  due:sum(BILLS, b => b.total - b.adv - b.paid), com:sum(BILLS, b => b.com),
  cost:sum(BILLS, b => recipeCost(SERVICES.find(s => s.name === b.svc))), exp:3200 };
const PACKAGE = { price:13000, items:[['Vitamin C Facial',5500,980],['Hair Treatment',4000,700],['Oil Massage',3000,420],['Shoulder Massage',2000,150]] };
const MONTH = (() => {
  const revenue = sum(SERVICES, s => s.price * s.month) + PACKAGE.price;
  const cost = sum(SERVICES, s => recipeCost(s) * s.month) + sum(PACKAGE.items, i => i[2]);
  const com = sum(STAFF, commission);
  const salary = sum(STAFF, e => e.basic + e.allow - e.ded);
  const other = [['Rent',180000],['Electricity and water',62000],['Marketing',25000],['Other salon expenses',18000]];
  const exp = sum(other, o => o[1]);
  return { revenue, cost, com, salary, other, exp, net: revenue - cost - com - salary - exp };
})();

const APPTS = [
  { c:'Customer A', s:'Keratin Treatment', from:9, to:12, who:[0,1], st:'Completed' },
  { c:'Customer B', s:'Vitamin C Facial', from:9.5, to:10.75, who:[2], st:'Completed' },
  { c:'Customer C', s:'Hair Cut & Style', from:12.25, to:13, who:[1], st:'Completed' },
  { c:'Customer D', s:'Hair Colour', from:13, to:15, who:[0], st:'Completed' },
  { c:'Customer E', s:'Oil Massage', from:15.5, to:16.5, who:[2], st:'Confirmed' },
  { c:'Customer F', s:'Hair Straightening', from:16, to:18, who:[0,4], st:'Booked' }
];
const hm = h => `${String(Math.floor(h)).padStart(2,'0')}:${String(Math.round((h % 1) * 60)).padStart(2,'0')}`;

const CUSTOMERS = [
  { id:'SM-C-0142', name:'Customer A', phone:'077 000 0001', bday:'30 Nov', reg:'12 Mar 2025' },
  { id:'SM-C-0087', name:'Customer B', phone:'077 000 0002', bday:'14 Feb', reg:'03 Nov 2024' },
  { id:'SM-C-0311', name:'Customer C', phone:'077 000 0003', bday:'02 Dec', reg:'19 Jan 2026' },
  { id:'SM-C-0204', name:'Customer D', phone:'077 000 0004', bday:'21 Jul', reg:'08 Aug 2025' },
  { id:'SM-C-0455', name:'Customer E', phone:'077 000 0005', bday:'29 Nov', reg:'02 Oct 2026' },
  { id:'SM-C-0486', name:'Customer F', phone:'077 000 0006', bday:'18 May', reg:'25 Nov 2026' }
];

/* ---------- UI state ---------- */
const fresh = () => ({ screen:'dashboard', role:'Owner', cust:0, ctab:'Visits', form:'Hair', who:{1:true}, mode:'Shared pool',
  split:60, method:'Card', done:false, emp:0, payroll:'Draft', svc:0, qty:null, stab:'Stock', pkg:[true,true,true,true], pkgPrice:PACKAGE.price,
  seg:'All consented', chan:'WhatsApp', tpl:'New promotion', report:'Daily closing', auto:{a:true,b:true,c:true,d:true,e:false,f:false},
  consent:true, saved:false });
let S = fresh();

/* ---------- screens ---------- */
const screens = {};

screens.login = () => `<div class="login"><div class="inner">
  <div class="mark"><div class="name">Salon Marian</div><div class="rule"></div><div class="tag">Hairdressing and aesthetic beauty therapy</div></div>
  <label class="lbox">${ico('mail')}<input placeholder="Email or staff ID" aria-label="Email or staff ID"></label>
  <label class="lbox">${ico('lock')}<input type="password" placeholder="Password" aria-label="Password"></label>
  <button class="lbtn" data-act="go" data-arg="dashboard">Sign in</button>
  <div class="powered">Each staff member has their own login</div>
  <div class="powered">Powered by Clever Project</div></div></div>`;

screens.dashboard = () => {
  const money = S.role === 'Owner';
  const low = STOCK.filter(isLow);
  return header('Dashboard', `<span class="cap">Fri 27 Nov 2026</span>${btn('New appointment', { filled:true, icon:'plus', act:'go', arg:'appointments' })}`) + `<div class="pad">
  <h3 class="sub">Today</h3><div class="stats">
    ${stat('Sales', rs(DAY.sales), `4 services · expenses ${rs(DAY.exp)}`, 'money', 'success')}
    ${stat('Received today', rs(DAY.received), `${rs(DAY.due)} outstanding`, 'wallet', 'info')}
    ${stat('Appointments', APPTS.length, '4 completed, 2 upcoming, 0 cancelled', 'calendar', 'violet')}
    ${stat('Low stock', low.length, 'Items at or below minimum', 'warning', 'error')}</div>
  ${money ? `<h3 class="sub">This month (1 to 27 Nov)</h3><div class="stats">
    ${stat('Revenue', rs(MONTH.revenue), '188 sales', 'up', 'success')}
    ${stat('Salary and commission', rs(MONTH.salary + MONTH.com), 'Draft payroll', 'badge', 'warning')}
    ${stat('Product cost', rs(MONTH.cost), 'Used in services', 'box', 'info')}
    ${stat('Net profit', rs(MONTH.net), 'After recorded expenses', 'chart', 'violet')}</div>` : ''}
  <div class="cols"><div><h3 class="sub">Today's schedule</h3><div class="card list">${APPTS.map(a => `<div class="li"><span class="tint sm tone-${TONE[a.st]}">${ico('clock')}</span><div class="t"><div>${a.c} · ${a.s}</div><div class="cap">${hm(a.from)} to ${hm(a.to)} · ${a.who.map(i => STAFF[i].name).join(' + ')}</div></div>${chip(a.st)}</div>`).join('')}</div></div>
  <div class="stack">
    <div class="card p stack s"><div class="row between"><span class="strong">Customers</span><span class="strong">486</span></div><div class="cap">Registered · 14 new this month</div></div>
    <div><h3 class="sub">Low stock</h3><div class="card list">${low.map(s => `<div class="li"><div class="t"><div>${s.name}</div><div class="cap">Minimum ${n0(s.min)} ${s.unit}</div></div>${chip(n0(s.qty) + ' ' + s.unit, 'warning')}</div>`).join('')}</div></div>
    <div><h3 class="sub">Birthdays this week</h3><div class="card list">${[4,0,2].map(i => `<div class="li"><span class="tint sm tone-violet">${ico('gift')}</span><div class="t"><div>${CUSTOMERS[i].name}</div><div class="cap">${CUSTOMERS[i].bday}</div></div>${S.role === 'Receptionist' ? '' : btn('Send wish', { sm:true, act:'go', arg:'messages' })}</div>`).join('')}</div></div>
    <div class="card p stack s"><div class="row between"><span class="strong">Active promotion</span>${chip('Active')}</div><div>Radiance Package · ${rs(PACKAGE.price)}</div><div class="cap">15 Nov to 31 Dec 2026 · 1 sold</div></div>
    <div class="card p stack s"><span class="strong">Attendance</span><div class="cap">5 of 5 checked in · 1 late (Rashmi, 09:22)</div></div>
  </div></div></div>`;
};

screens.appointments = () => {
  const sel = Object.keys(S.who).filter(k => S.who[k]).map(Number);
  const clash = sel.filter(i => APPTS.some(a => a.who.includes(i) && 16 < a.to && 17.5 > a.from));
  return header('Appointments', '<span class="cap">Day view by employee · Fri 27 Nov 2026</span>') + `<div class="pad stack">
  <div class="card scrollx"><div class="cal"><div class="hd"></div>${STAFF.map(e => `<div class="hd">${e.name}</div>`).join('')}
    <div class="times">${[9,10,11,12,13,14,15,16,17].map(h => `<span style="top:${(h - 9) * 60 + 2}px">${hm(h)}</span>`).join('')}</div>
    ${STAFF.map((e, i) => `<div class="col">${APPTS.filter(a => a.who.includes(i)).map(a => `<div class="appt tone-${TONE[a.st]}" style="top:${(a.from - 9) * 60 + 1}px;height:${(a.to - a.from) * 60 - 2}px"><b>${a.c}</b><span>${a.s}</span>${a.who.length > 1 ? `<span>With ${a.who.filter(w => w !== i).map(w => STAFF[w].name).join(', ')}</span>` : ''}${a.to - a.from >= 1 ? `<span>${a.st}</span>` : ''}</div>`).join('')}</div>`).join('')}
  </div></div>
  <div class="cols"><div class="card p stack"><h3 class="sub" style="margin:0">New appointment</h3>
    <div class="form">${field('Search customer (phone or ID)', '077 000 0002')}${field('Customer name', 'Customer B')}
      ${field('Date', '27 Nov 2026')}${field('Service', 'Hair Cut & Style', { options:SERVICES.map(s => s.name) })}
      ${field('Start', '16:00')}${field('Finish', '17:30')}
      ${field('Estimated price (Rs.)', '2,500')}${field('Status', 'Booked', { options:['Booked','Confirmed','Arrived','In progress','Completed','Cancelled','No-show'] })}
      ${field('Advance paid (Rs.)', '500')}${field('Balance (Rs.)', '2,000')}
      ${field('Special instructions', 'Prefers a short layered style', { wide:true, area:true })}</div>
    <div class="field"><span>Assigned employees (choose one or more)</span><div class="row">${STAFF.filter(e => e.rate).map(e => { const i = STAFF.indexOf(e); return `<button class="pick${S.who[i] ? ' on' : ''}" aria-pressed="${!!S.who[i]}" data-act="who" data-arg="${i}">${e.name}</button>`; }).join('')}</div></div>
    ${clash.length ? info('error', 'Schedule conflict', `${clash.map(i => STAFF[i].name).join(', ')} already has a booking between 16:00 and 17:30.`) : sel.length ? info('success', 'Available', 'No overlap for the selected staff.') : info('warning', 'No staff', 'Choose at least one employee.')}
    <div class="row">${btn('Save appointment', { filled:true, disabled:!sel.length || clash.length })}${btn('Clear staff', { act:'clearwho' })}</div></div>
  <div class="card p stack s"><span class="strong">Status flow</span><div class="row">${['Booked','Confirmed','Arrived','In progress','Completed'].map(s => chip(s)).join('<span class="muted">›</span>')}</div><div class="row">${chip('Cancelled')}${chip('No-show')}</div><div class="cap">Stock and commission change only when a service is confirmed Completed.</div>${btn('Open billing for Customer A', { act:'go', arg:'billing' })}</div></div></div>`;
};

screens.customers = () => {
  const c = CUSTOMERS[S.cust];
  const body = {
    'Visits': () => `<div class="scrollx">${table(['Date','Service','Staff','>Price','Status'], [['27 Nov 2026','Keratin Treatment','Nadeesha, Tharushi',rs(10000),chip('Completed')],['09 Oct 2026','Hair Cut & Style','Tharushi',rs(2500),chip('Completed')],['14 Aug 2026','Vitamin C Facial','Ishani',rs(5500),chip('Completed')],['02 Jun 2026','Hair Colour','Nadeesha',rs(7500),chip('Completed')]])}</div>`,
    'Consultations': () => `<div class="list">${[['27 Nov 2026','Hair','Nadeesha'],['14 Aug 2026','Skin','Ishani'],['02 Jun 2026','Hair','Nadeesha']].map(r => `<div class="li"><span class="tint sm tone-info">${ico('clipboard')}</span><div class="t"><div>${r[1]} consultation</div><div class="cap">${r[0]} · ${r[2]} · signed</div></div>${btn('View', { sm:true, act:'go', arg:'consultation' })}</div>`).join('')}</div>`,
    'Products used': () => `<div class="scrollx">${table(['Date','Product','>Quantity','>Cost'], [['27 Nov 2026','Keratin product','100 ml',rs(1000)],['27 Nov 2026','Salon shampoo','50 ml',rs(250)],['27 Nov 2026','Conditioner','50 ml',rs(200)],['27 Nov 2026','Consumables set','1',rs(150)]])}</div>`,
    'Payments': () => `<div class="scrollx">${table(['Date','Invoice','Method','>Amount'], [['20 Nov 2026','Advance','Bank',rs(3000)],['27 Nov 2026','INV-1127-01','Card',rs(7000)],['09 Oct 2026','INV-1009-03','Cash',rs(2500)]])}</div>`,
    'Photos and feedback': () => `<div class="pad stack"><div class="cols even"><div class="photo">Before photo<br>27 Nov 2026</div><div class="photo">After photo<br>27 Nov 2026</div></div>${info('success', 'Photo consent', 'Given on 27 Nov 2026 for the salon record only.')}<div><span class="strong">Feedback:</span> Happy with the smoothness. Asked for home-care advice.</div></div>`,
    'Messages': () => `<div class="scrollx">${table(['Date','Occasion','Channel','Status'], [['20 Nov 2026','Booking confirmation','WhatsApp',chip('Delivered')],['26 Nov 2026','Reminder','WhatsApp',chip('Delivered')],['30 Nov 2026','Birthday wish','WhatsApp',chip('Scheduled')]])}</div>`
  };
  if (S.role === 'Receptionist') delete body.Consultations;
  const cur = body[S.ctab] ? S.ctab : 'Visits';
  return header('Customers', btn('Register customer', { filled:true, icon:'plus' })) + `<div class="pad cols side">
    <div class="stack s"><label class="input">${ico('search')}<input placeholder="Phone, customer ID or name" aria-label="Search customers"></label><div class="card list">${CUSTOMERS.map((x, i) => `<button class="li${i === S.cust ? ' on' : ''}" data-act="cust" data-arg="${i}"><div class="t"><div class="strong">${x.name}</div><div class="cap">${x.id} · ${x.phone}</div></div></button>`).join('')}</div><div class="cap">486 registered customers</div></div>
    <div class="stack"><div class="card p stack s"><div class="row between"><div><h3 class="sub" style="margin:0">${c.name}</h3><div class="cap">${c.id} · registered ${c.reg}</div></div><div class="row">${chip('Marketing consent', 'success')}${btn('Book', { filled:true, act:'go', arg:'appointments' })}</div></div>
      <div class="row" style="gap:24px"><span>${ico('phone')} ${c.phone}</span><span>${ico('gift')} ${c.bday}</span></div><div class="cap">Note: sensitivity to strong fragrance. Visible to authorised staff.</div></div>
    ${tabs('ctab', Object.keys(body), cur)}<div class="card">${body[cur]()}</div><div class="cap">History is sample data and is shown for every customer in this mockup.</div></div></div>`;
};

screens.consultation = () => {
  const hair = S.form === 'Hair';
  const f = hair ? [['Hair type and texture','Wavy, medium thickness'],['Scalp condition','Slightly dry'],['Previous chemical treatments','Straightening, Jan 2026'],['Hair colour history','Dark brown, Jun 2026'],['Damage and condition','Mild dryness at ends'],['Goals and expectations','Smooth, easy to manage'],['Allergies or sensitivities','Fragrance sensitivity'],['Recommended treatment','Keratin Treatment'],['Products used','Keratin product, shampoo, conditioner'],['Home-care advice','Sulphate-free shampoo; no tying for 48 h']]
    : [['Skin type','Combination'],['Skin condition','Dull, mild dehydration'],['Concerns and goals','Brightness, even tone'],['Allergy and sensitivity history','Fragrance sensitivity'],['Previous facial treatments','Clean-up facial, May 2026'],['Current skincare routine','Cleanser, moisturiser, sunscreen'],['Recommended treatment','Vitamin C Facial'],['Products used','Vitamin C serum, facial kit'],['Aftercare instructions','Sunscreen daily; avoid scrubs for 3 days']];
  return header('Consultations', picks('form', ['Hair','Skin'], S.form)) + `<div class="pad cols"><div class="card p stack">
    <div><h3 class="sub" style="margin:0">${S.form} consultation</h3><div class="cap">Customer A · SM-C-0142 · 27 Nov 2026 · ${hair ? 'Stylist: Nadeesha' : 'Therapist: Ishani'}</div></div>
    ${info('warning', 'Check before starting', 'Recorded sensitivity: fragrance. Patch test where the product requires it.')}
    <div class="form">${f.map(x => field(x[0], x[1])).join('')}${field(hair ? "Stylist's notes" : "Therapist's notes", '', { wide:true, area:true })}</div>
    <label class="check"><input type="checkbox" data-act="toggle" data-arg="consent"${S.consent ? ' checked' : ''}>Customer agrees to the treatment and to this record being kept</label>
    <div class="sign">Customer signs here on the tablet</div>
    <div class="row">${btn('Save new record', { filled:true, act:'toggle', arg:'saved', disabled:!S.consent })}${btn('Attach photo')}</div>
    ${S.saved ? info('success', 'Saved', 'A new dated record was added. Earlier records are unchanged.') : ''}</div>
  <div class="stack s"><span class="strong">Earlier records</span><div class="card list">${[['14 Aug 2026','Skin','Ishani'],['02 Jun 2026','Hair','Nadeesha'],['18 Jan 2026','Hair','Tharushi']].map(r => `<div class="li"><div class="t"><div>${r[1]} · ${r[0]}</div><div class="cap">${r[2]} · locked after signature</div></div>${btn('View', { sm:true })}</div>`).join('')}</div><div class="cap">Consultation forms support the professional's own assessment. They do not give medical advice.</div></div></div>`;
};

screens.billing = () => {
  const svc = SERVICES[0], cost = recipeCost(svc), base = svc.price;
  const a = S.split;
  const rows = S.mode === 'Shared pool' ? [['Nadeesha','Performed', a + '% of pool', base * .10 * a / 100], ['Tharushi','Assisted', (100 - a) + '% of pool', base * .10 * (100 - a) / 100]]
    : S.mode === 'Own rate each' ? [['Nadeesha','Performed','10% of price', base * .10], ['Tharushi','Assisted','5% of price', base * .05]]
    : [['Nadeesha','Performed','Manager amount', 650], ['Tharushi','Assisted','Manager amount', 350]];
  const com = sum(rows, r => r[3]);
  return header('Service completion and payment', chip(S.done ? 'Completed' : 'In progress')) + `<div class="pad cols"><div class="stack">
    <div class="card p"><span class="strong">Customer A · Keratin Treatment</span><div class="cap">SM-C-0142 · 09:00 to 12:00 · Nadeesha + Tharushi</div></div>
    <div><h3 class="sub">1. Products actually used</h3><div class="card scrollx">${table(['Product','>Expected','>Actual','>Unit cost','>Cost'], svc.recipe.map(r => { const p = P(r[0]); return [p.name, `${r[1]} ${p.unit}`, `${r[1]} ${p.unit}`, rs(p.cost), rs(p.cost * r[1])]; }), ['Total','','','',rs(cost)])}</div></div>
    ${S.role === 'Receptionist' ? '' : `<div><h3 class="sub">2. Staff and commission</h3><div class="stack s">${picks('mode', ['Shared pool','Own rate each','Manager decides'], S.mode)}
      ${S.mode === 'Shared pool' ? `<label class="row">Nadeesha's share <input type="range" min="0" max="100" step="5" value="${a}" data-input="split" aria-label="Nadeesha share of the commission pool"> <b>${a}%</b></label>` : ''}
      <div class="card scrollx">${table(['Employee','Role','Rule','>Commission'], rows.map(r => [r[0], r[1], r[2], rs(r[3])]), ['Total','','',rs(com)])}</div></div></div>`}</div>
  <div class="stack"><div class="card p"><h3 class="sub">3. Payment</h3>
      <div class="sum"><span>Service price</span><span>${rs(base)}</span></div><div class="sum"><span>Discount</span><span>${rs(0)}</span></div><div class="sum"><span>Advance (20 Nov, bank)</span><span>- ${rs(3000)}</span></div><div class="sum total"><span>Balance</span><span>${rs(base - 3000)}</span></div>
      <div class="stack s" style="margin-top:12px">${picks('method', ['Cash','Card','Bank'], S.method)}${field('Amount received (Rs.)', '7,000')}</div></div>
    ${S.role === 'Receptionist' ? '' : `<div class="card p"><span class="strong">Service result</span><div class="sum"><span>Revenue</span><span>${rs(base)}</span></div><div class="sum"><span>Product cost</span><span>- ${rs(cost)}</span></div><div class="sum"><span>Commission</span><span>- ${rs(com)}</span></div><div class="sum total"><span>Gross profit</span><span>${rs(base - cost - com)}</span></div><div class="cap">Before salaries, rent and other overheads. Hidden from reception.</div></div>`}
    ${btn(S.done ? 'Service completed' : 'Complete service and take payment', { filled:true, icon:'check', act:'complete', disabled:S.done })}</div></div>
    ${S.dialog ? `<div class="overlay"><div class="dialog" role="dialog" aria-modal="true" aria-label="Service completed"><div class="dbody stack s"><h3 class="sub" style="margin:0">Service completed</h3><div>${S.method} payment of ${rs(7000)} recorded. Balance ${rs(0)}.</div>${table(['Stock','>Before','>Used','>After'], svc.recipe.map(r => { const p = P(r[0]); return [p.name, n0(p.qty + r[1]), n0(r[1]), `${n0(p.qty)} ${p.unit}`]; }))}<div class="cap">Customer history, commission records and reports were updated in the same step.</div></div><div class="dfoot">${btn('Print receipt')}${btn('Done', { filled:true, act:'close' })}</div></div></div>` : ''}`;
};

screens.staff = () => {
  const e = STAFF[S.emp];
  return header('Staff and attendance', btn('Add employee', { filled:true, icon:'plus' })) + `<div class="pad stack">
  <div class="card scrollx">${table(['Employee','Position','Check in','Check out','Today','>Late days','>Leave','>Absent','Overtime'], STAFF.map(x => [`<b>${x.name}</b>`, x.role, x.inT, x.outT, chip(x.att), x.late, x.leave, x.absent, x.ot]))}</div>
  <div class="cols side"><div class="card list">${STAFF.map((x, i) => `<button class="li${i === S.emp ? ' on' : ''}" data-act="emp" data-arg="${i}"><span class="tint sm tone-violet">${ico('user')}</span><div class="t"><div>${x.full}</div><div class="cap">${x.id}</div></div></button>`).join('')}</div>
  <div class="card p stack"><div class="row between"><h3 class="sub" style="margin:0">${e.full}</h3><div class="row">${btn('Check out', { icon:'clock' })}${btn('Request leave')}${btn('Correct attendance')}</div></div>
    <div class="form">${field('Employee ID', e.id)}${field('Contact number', e.phone)}${field('Position', e.role)}${field('Joining date', e.joined)}${S.role === 'Owner' ? field('Basic salary (Rs.)', n0(e.basic)) + field('Default commission (%)', String(e.rate)) + field('Allowances (Rs.)', n0(e.allow)) + field('Deductions this month (Rs.)', n0(e.ded)) : ''}</div>
    <div class="cap">Attendance corrections need manager approval and are written to the activity log.</div></div></div></div>`;
};

screens.payroll = () => {
  const e = STAFF[S.emp], locked = S.payroll === 'Approved';
  return header('Payroll · November 2026', `${chip(S.payroll)}${btn(locked ? 'Approved and locked' : 'Approve and lock', { filled:true, icon:'lock', act:'approve', disabled:locked })}${btn('Export Excel')}`) + `<div class="pad stack">
  ${locked ? info('success', 'Locked', 'Changes now need an adjustment entry in the next open period.') : info('warning', 'Draft', 'Review attendance and commission before approval.')}
  <div class="card scrollx"><table class="tbl"><thead><tr>${['Employee','>Basic','>Commission','>Allowances','>Deductions','>Net salary'].map(h => `<th${h[0] === '>' ? ' class="num"' : ''}>${h.replace('>','')}</th>`).join('')}</tr></thead><tbody>${STAFF.map((x, i) => `<tr class="${i === S.emp ? 'on' : ''}"><td><button class="btn sm" data-act="emp" data-arg="${i}">${x.name}</button></td>${[x.basic, commission(x), x.allow, x.ded, netPay(x)].map(v => `<td class="num">${rs(v)}</td>`).join('')}</tr>`).join('')}</tbody><tfoot><tr><td>Total</td>${[x => x.basic, commission, x => x.allow, x => x.ded, netPay].map(f => `<td class="num">${rs(sum(STAFF, f))}</td>`).join('')}</tr></tfoot></table></div>
  <div class="cols even"><div class="card p"><h3 class="sub">Salary sheet · ${e.full}</h3><div class="sum"><span>Basic salary</span><span>${rs(e.basic)}</span></div><div class="sum"><span>Service commission</span><span>${rs(commission(e))}</span></div><div class="sum"><span>Allowances</span><span>${rs(e.allow)}</span></div><div class="sum"><span>Deductions (unpaid leave or lateness)</span><span>- ${rs(e.ded)}</span></div><div class="sum total"><span>Net salary</span><span>${rs(netPay(e))}</span></div><div class="cap">EPF, ETF and tax lines are added once the accountant confirms the rules.</div></div>
  <div class="card"><div class="p" style="padding:16px"><span class="strong">Commission trace</span><div class="cap">In the built system each line opens the services behind it.</div></div>${Object.keys(e.com).length ? table(['Service group','>Commission'], Object.entries(e.com).map(([k, v]) => [k, rs(v)]), ['Total', rs(commission(e))]) : '<div class="pad muted">No service commission for this role.</div>'}</div></div></div>`;
};

screens.services = () => {
  const s = SERVICES[S.svc];
  const q = S.qty || s.recipe.map(r => r[1]);
  const cost = sum(s.recipe, (r, i) => P(r[0]).cost * q[i]), com = s.price * .10, gp = s.price - cost - com;
  return header('Services and costing', btn('Add service', { filled:true, icon:'plus' })) + `<div class="pad cols side">
  <div class="card list">${SERVICES.map((x, i) => `<button class="li${i === S.svc ? ' on' : ''}" data-act="svc" data-arg="${i}"><div class="t"><div class="strong">${x.name}</div><div class="cap">${x.cat} · ${x.mins} min</div></div><span>${rs(x.price)}</span></button>`).join('')}</div>
  <div class="stack"><div class="card p"><div class="row between"><div><h3 class="sub" style="margin:0">${s.name}</h3><div class="cap">${s.cat} · ${chip('Active')}</div></div>${btn('Reset quantities', { act:'svc', arg:S.svc })}</div></div>
    <div class="card scrollx">${table(['Product','>Quantity','Unit','>Unit cost','>Cost'], s.recipe.map((r, i) => { const p = P(r[0]); return [p.name, `<span class="input w-s" style="display:inline-flex"><input type="number" min="0" value="${q[i]}" data-input="qty" data-arg="${i}" aria-label="${p.name} quantity"></span>`, p.unit, rs(p.cost), rs(p.cost * q[i])]; }), ['Total product cost','','','',rs(cost)])}</div>
    <div class="cols even"><div class="card p"><div class="sum"><span>Selling price</span><span>${rs(s.price)}</span></div><div class="sum"><span>Product cost</span><span>- ${rs(cost)}</span></div><div class="sum"><span>Balance before commission</span><span>${rs(s.price - cost)}</span></div><div class="sum"><span>Commission (10%)</span><span>- ${rs(com)}</span></div><div class="sum"><span>Other service expenses</span><span>${rs(0)}</span></div><div class="sum total"><span>Gross profit</span><span>${rs(gp)}</span></div></div>
    <div class="card p stack s"><span class="strong">Margin</span><div style="font-size:26px;font-weight:700">${Math.round(gp / s.price * 100)}%</div><div class="bar"><i style="width:${Math.max(0, Math.min(100, gp / s.price * 100))}%"></i></div><div class="cap">Unit costs come from the weighted average purchase cost. A manager can enter a manual cost with a reason.</div></div></div></div></div>`;
};

screens.inventory = () => {
  const low = STOCK.filter(isLow);
  const views = {
    'Stock': () => table(['Product','Brand','Category','Supplier','>Cost / unit','>On hand','>Minimum','Expiry','Batch','Status'], STOCK.map(s => [`<b>${s.name}</b>`, s.brand, s.cat, s.sup, 'Rs. ' + s.cost, `${n0(s.qty)} ${s.unit}`, n0(s.min), s.exp, s.batch, isLow(s) ? chip('Low') : s.k === 'dev' ? chip('Expiring') : chip('In stock')])),
    'Movements': () => table(['Time','Type','Product','>Change','Reference','By'], [['12:00','Service use','Keratin product','-100 ml','INV-1127-01','Nadeesha'],['12:00','Service use','Salon shampoo','-50 ml','INV-1127-01','Nadeesha'],['12:00','Service use','Conditioner','-50 ml','INV-1127-01','Nadeesha'],['12:00','Service use','Consumables set','-1 set','INV-1127-01','Nadeesha'],['10:45','Service use','Vitamin C serum','-10 ml','INV-1127-02','Ishani'],['10:45','Service use','Facial kit','-1 set','INV-1127-02','Ishani'],['13:00','Service use','Salon shampoo','-30 ml','INV-1127-03','Tharushi'],['13:00','Service use','Styling serum','-7 ml','INV-1127-03','Tharushi'],['15:00','Service use','Hair colour tube','-2 tube','INV-1127-04','Nadeesha'],['15:00','Service use','Developer 6%','-100 ml','INV-1127-04','Nadeesha'],['15:00','Service use','Salon shampoo','-40 ml','INV-1127-04','Nadeesha']]),
    'Reorder': () => table(['Product','Supplier','>On hand','>Minimum','Action'], low.map(s => [s.name, s.sup, `${n0(s.qty)} ${s.unit}`, n0(s.min), btn(S['ord' + s.k] ? 'Ordered · mark received' : 'Mark ordered', { sm:true, act:'toggle', arg:'ord' + s.k })])),
    'Purchases': () => table(['Date','Supplier','Invoice','Items','>Amount','Status'], [['18 Nov 2026','Supplier A','A-2210','Shampoo, keratin',rs(48000),chip('Paid')],['11 Nov 2026','Supplier C','C-0873','Facial kits',rs(19000),chip('Paid')],['04 Nov 2026','Supplier B','B-1147','Colour, developer',rs(26500),chip('Partial')]]),
    'Damaged or expired': () => table(['Date','Product','>Quantity','Reason','Approved by','>Cost'], [['06 Nov 2026','Conditioner','200 ml','Leaking bottle','Manager',rs(800)]])
  };
  return header('Stock and inventory', `${btn('Adjust stock')}${btn('Record purchase', { filled:true, icon:'plus' })}`) + `<div class="pad stack"><div class="stats" style="margin:0">
    ${stat('Stock value', rs(sum(STOCK, s => s.qty * s.cost)), 'At average cost', 'box', 'info')}${stat('Products', STOCK.length, 'Tracked items', 'clipboard', 'violet')}${stat('Low stock', low.length, 'Reorder now', 'warning', 'error')}${stat('Expiring soon', 1, 'Developer 6%, 15 Dec', 'clock', 'warning')}</div>
    ${tabs('stab', Object.keys(views), S.stab)}<div class="card scrollx">${views[S.stab]()}</div></div>`;
};

screens.promotions = () => {
  const items = PACKAGE.items.filter((x, i) => S.pkg[i]), reg = sum(items, x => x[1]), cost = sum(items, x => x[2]), price = S.pkgPrice, com = price * .10;
  return header('Promotions and packages', btn('New package', { filled:true, icon:'plus' })) + `<div class="pad stack">
  <div class="cols three">${[['Radiance Package','Active','15 Nov to 31 Dec 2026',rs(PACKAGE.price),'1 sold · redeemed'],['Christmas Glow','Scheduled','10 Dec to 31 Dec 2026',rs(9500),'Turns on by itself'],['Deepavali Offer','Expired','01 Nov to 10 Nov 2026',rs(6500),'Turned off automatically']].map(p => `<div class="card p promo"><div class="row between"><span class="strong">${p[0]}</span>${chip(p[1])}</div><div class="cap">${p[2]}</div><div style="font-size:22px;font-weight:700" class="accent">${p[3]}</div><div class="cap">${p[4]}</div></div>`).join('')}</div>
  <div class="cols"><div class="card p stack"><h3 class="sub" style="margin:0">Package builder · Radiance Package</h3><div class="stack s">${PACKAGE.items.map((x, i) => `<label class="row between"><span class="check"><input type="checkbox" data-act="pkg" data-arg="${i}"${S.pkg[i] ? ' checked' : ''}>${x[0]}</span><span>${rs(x[1])} <span class="cap">cost ${rs(x[2])}</span></span></label>`).join('')}</div>
    <div class="form"><label class="field"><span>Package price (Rs.)</span><span class="input"><input type="number" value="${price}" data-input="pkgPrice"></span></label>${field('Commission treatment', '10% of package price', { options:['10% of package price','Share by service value','Fixed amount'] })}${field('Start date', '15 Nov 2026')}${field('End date', '31 Dec 2026')}${field('Eligible days', 'Every day', { options:['Every day','Weekdays'] })}${field('Usage limit', '1 per customer')}</div></div>
  <div class="card p"><span class="strong">Profit check</span><div class="sum"><span>Regular price</span><span>${rs(reg)}</span></div><div class="sum"><span>Customer saves</span><span>${rs(reg - price)}</span></div><div class="sum"><span>Package price</span><span>${rs(price)}</span></div><div class="sum"><span>Product cost</span><span>- ${rs(cost)}</span></div><div class="sum"><span>Commission</span><span>- ${rs(com)}</span></div><div class="sum total"><span>Margin</span><span>${rs(price - cost - com)}</span></div>${price > reg ? info('warning', 'Check price', 'Package costs more than the services bought separately.') : price - cost - com < 0 ? info('error', 'Loss', 'This price does not cover direct costs.') : ''}</div></div></div>`;
};

screens.messages = () => {
  const count = { 'All consented':312, 'Birthdays this week':3, 'Not visited 90 days':41, 'Skin customers':96 };
  const tpl = {
    'New promotion':'Dear Valued Customer,\n\nSalon Marian has introduced a special new beauty package!\n\nEnjoy our latest treatments with personalised care from our professional team.\n\nContact us to discover the package details and reserve your appointment.\n\nSalon Marian\nReply STOP to opt out.',
    'Birthday':'Happy birthday, {name}!\n\nWarm wishes from everyone at Salon Marian. We have a birthday offer for you this week.\n\nReply STOP to opt out.',
    'Appointment':'Hi {name}, your {service} at Salon Marian is confirmed for {date} at {time}.',
    'Reminder':'Hi {name}, a reminder of your {service} tomorrow at {time}. Salon Marian',
    'Aftercare':'Hi {name}, thank you for visiting. Your after-care advice: {aftercare}',
    'Return visit':'Hi {name}, it is a good time for your next {service}. Reply to book. Reply STOP to opt out.' };
  const autos = [['a','Booking confirmation','When an appointment is saved'],['b','Appointment reminder','1 day before'],['c','Birthday wish','9:00 AM on the birthday'],['d','After-care follow-up','Evening after the service'],['e','Return reminder','Interval set per service'],['f','New promotion','Only when a manager sends it']];
  return header('Messages', btn(`Send to ${count[S.seg]} customers`, { filled:true, icon:'message', act:'toggle', arg:'sent' })) + `<div class="pad stack">
  ${S.sent ? info('success', 'Queued', 'Delivery status appears in the history when the provider reports it.') : ''}
  <div class="cols even"><div class="card p stack"><div class="field"><span>Customer group</span>${picks('seg', Object.keys(count), S.seg)}</div><div class="field"><span>Channel</span>${picks('chan', ['WhatsApp','SMS'], S.chan)}</div><div class="field"><span>Approved template</span>${picks('tpl', Object.keys(tpl), S.tpl)}</div>${info('info', 'Consent filter', 'Customers without marketing consent, or who opted out, are left out of promotions.')}</div>
  <div class="card p stack s"><span class="strong">Preview · ${S.chan}</span><div class="bubble">${tpl[S.tpl]}</div><div class="cap">Provider charges and template approval apply.</div></div></div>
  <div class="cols even"><div class="card list">${autos.map(a => `<div class="li"><div class="t"><div>${a[1]}</div><div class="cap">${a[2]}</div></div>${sw('auto.' + a[0], S.auto[a[0]], a[1])}</div>`).join('')}</div>
  <div class="card scrollx">${table(['Date','Message','>Sent','>Failed','Status'], [['26 Nov','Reminders','6','0',chip('Delivered')],['20 Nov','Radiance Package','298','7',chip('Sent')],['19 Nov','Birthday','2','0',chip('Delivered')],['12 Nov','Return visit','18','2',chip('Sent')]])}</div></div></div>`;
};

screens.reports = () => {
  const m = MONTH;
  const views = {
    'Daily closing': () => `<div class="stack"><div class="card scrollx">${table(['Invoice','Service','Method','>Total','>Advance','>Today','>Due'], BILLS.map(b => [b.no, b.svc, b.method, rs(b.total), rs(b.adv), rs(b.paid), rs(b.total - b.adv - b.paid)]), ['Total','','',rs(DAY.sales),rs(DAY.adv),rs(DAY.received),rs(DAY.due)])}</div>
      <div class="cols even"><div class="card p">${['Cash','Card','Bank'].map(k => `<div class="sum"><span>${k}</span><span>${rs(sum(BILLS.filter(b => b.method === k), b => b.paid))}</span></div>`).join('')}<div class="sum total"><span>Received today</span><span>${rs(DAY.received)}</span></div></div>
      <div class="card p"><div class="sum"><span>Product usage cost</span><span>${rs(DAY.cost)}</span></div><div class="sum"><span>Commission earned</span><span>${rs(DAY.com)}</span></div><div class="sum"><span>Expenses recorded</span><span>${rs(DAY.exp)}</span></div><div class="sum"><span>Attendance</span><span>5 present · 1 late</span></div></div>${btn('Close the day', { filled:true, icon:'lock' })}</div></div>`,
    'Profit and loss': () => `<div class="card p" style="max-width:560px"><div class="sum"><span>Service and package revenue</span><span>${rs(m.revenue)}</span></div><div class="sum"><span>Product usage cost</span><span>- ${rs(m.cost)}</span></div><div class="sum"><span>Commission</span><span>- ${rs(m.com)}</span></div><div class="sum total"><span>Gross profit</span><span>${rs(m.revenue - m.cost - m.com)}</span></div><div class="sum"><span>Salaries after allowances and deductions</span><span>- ${rs(m.salary)}</span></div>${m.other.map(o => `<div class="sum"><span>${o[0]}</span><span>- ${rs(o[1])}</span></div>`).join('')}<div class="sum total"><span>Net profit</span><span>${rs(m.net)}</span></div><div class="cap">Month to date. Payroll is still a draft. Stock purchases are listed separately; the profit figure uses product actually consumed.</div></div>`,
    'Expenses': () => `<div class="stack"><div class="row">${btn('Record expense', { filled:true, icon:'plus' })}<span class="cap">Month to date, by category</span></div><div class="card scrollx">${table(['Category','>Amount'], m.other.map(o => [o[0], rs(o[1])]), ['Total', rs(m.exp)])}</div><div class="card p"><div class="sum"><span>Today: refreshments and cleaning (cash)</span><span>${rs(DAY.exp)}</span></div><div class="cap">Included in Other salon expenses.</div></div></div>`,
    'Service revenue': () => `<div class="card scrollx">${table(['Service','>Sold','>Revenue','>Product cost','>Revenue less product cost'], [...SERVICES.map(s => [s.name, s.month, rs(s.price * s.month), rs(recipeCost(s) * s.month), rs((s.price - recipeCost(s)) * s.month)]), ['Radiance Package', 1, rs(PACKAGE.price), rs(sum(PACKAGE.items, i => i[2])), rs(PACKAGE.price - sum(PACKAGE.items, i => i[2]))]], ['Total', sum(SERVICES, s => s.month) + 1, rs(m.revenue), rs(m.cost), rs(m.revenue - m.cost)])}</div>`,
    'Employee performance': () => `<div class="card scrollx">${table(['Employee','Position','>Commission','>Share of all commission'], STAFF.map(e => [e.full, e.role, rs(commission(e)), Math.round(commission(e) / m.com * 100) + '%']), ['Total','',rs(m.com),'100%'])}</div>`
  };
  if (S.role === 'Manager') { delete views['Profit and loss']; delete views['Employee performance']; }
  const cur = views[S.report] ? S.report : 'Daily closing';
  return header('Reports', `${btn('Export PDF')}${btn('Export Excel')}`) + `<div class="pad stack">${tabs('report', Object.keys(views), cur)}${views[cur]()}</div>`;
};

screens.settings = () => {
  const m = [['Dashboard','Full','Operations','Limited','Own day'],['Customers','Full','Full','Full','Assigned'],['Consultations','Full','Full','View alerts','Assigned'],['Appointments','Full','Full','Full','Assigned'],['Payments','Full','Full','Record','No'],['Staff and attendance','Full','No salary','Own','Own'],['Payroll and salary','Full','No','No','Own sheet'],['Services and stock','Full','Full','No','Record usage'],['Profit reports','Full','No','No','No'],['Promotions and messages','Full','Full','No','No'],['Users and settings','Full','No','No','No']];
  return header('Settings and users', btn('Add user', { filled:true, icon:'plus' })) + `<div class="pad stack">
  <div class="card scrollx">${table(['Module','Owner','Manager','Receptionist','Hairdresser / Therapist'], m.map(r => r.map((c, i) => i === 0 ? c : chip(c, c === 'Full' ? 'success' : c === 'No' ? 'plain' : 'info'))))}</div>
  <div class="cols even"><div class="card p stack"><span class="strong">Commission rules</span><div class="form">${field('Default service commission (%)', '10')}${field('Calculated on', 'Price after discount', { options:['Full service price','Price after discount','Amount collected'] })}${field('Two or more staff', 'Shared pool', { options:['Shared pool','Own rate each','Manager decides'] })}${field('Product commission', 'Off', { options:['Off','On'] })}</div><div class="cap">Rules by employee or service override the default. Changes apply to new services only.</div></div>
  <div class="stack"><div class="card p stack s"><div class="row between"><span class="strong">Daily backup</span>${chip('Completed')}</div><div class="cap">Last run 27 Nov 2026, 02:00 · restore test due monthly</div></div>
  <div class="card list">${[['15:02','Kavindi recorded Rs. 5,000 on INV-1127-04'],['11:40','Manager changed Conditioner minimum 1,500 to 2,000'],['09:22','Rashmi checked in (late)']].map(a => `<div class="li"><span class="cap">${a[0]}</span><div class="t">${a[1]}</div></div>`).join('')}</div></div></div></div>`;
};

screens.myday = () => `<div class="pad stack"><div><h3 class="sub" style="margin:0">My day</h3><div class="cap">Ishani · Fri 27 Nov 2026 · checked in 09:05</div></div>
  <div class="card p stack s"><div class="row between"><span class="strong">15:30 · Customer E</span>${chip('Confirmed')}</div><div>Oil Massage · 60 min</div>${info('warning', 'Note', 'Check allergy history before applying oil.')}<div class="row">${btn('Consultation', { icon:'clipboard' })}${btn('Start service', { filled:true })}</div></div>
  <div class="card p stack s"><div class="row between"><span class="strong">09:30 · Customer B</span>${chip('Completed')}</div><div>Vitamin C Facial</div><div class="sum"><span>Vitamin C serum</span><span>10 ml</span></div><div class="sum"><span>Facial kit</span><span>1 set</span></div></div>
  <div class="card p"><div class="sum"><span>My commission today</span><span class="strong">${rs(550)}</span></div></div></div>`;

/* ---------- shell ---------- */
const NAV = [['myday','My day','clock'],['dashboard','Dashboard','dashboard'],['appointments','Appointments','calendar'],['customers','Customers','people'],['consultation','Consultations','clipboard'],['billing','Service and payment','money'],'-',['staff','Staff and attendance','badge'],['payroll','Payroll','wallet'],'-',['services','Services and costing','scissors'],['inventory','Stock','box'],'-',['promotions','Promotions','gift'],['messages','Messages','message'],['reports','Reports','chart'],'grow',['settings','Settings','settings']];
const ACCESS = { Owner:NAV.filter(Array.isArray).map(n => n[0]).filter(k => k !== 'myday'), Manager:['dashboard','appointments','customers','consultation','billing','staff','services','inventory','promotions','messages','reports'], Receptionist:['dashboard','appointments','customers','billing'], Therapist:['myday','consultation'] };
const USERS = { Owner:'owner', Manager:'manager', Receptionist:'kavindi', Therapist:'ishani' };

function app() {
  const allow = ACCESS[S.role];
  let screen = S.screen;
  if (screen !== 'login' && !allow.includes(screen)) screen = allow[0];
  if (screen === 'login') return `<div class="window">${screens.login()}</div>`;
  let html = screens[screen]();
  return `<div class="window"><div class="titlebar"><span class="wordmark">Salon <b>Marian</b></span><span class="badge">SALON</span><span class="spacer"></span><span class="sync"><span class="dot"></span>Online · saved</span><span class="email cap">${USERS[S.role]}</span><span class="role">${S.role}</span><button class="iconbtn" aria-label="Sign out" data-act="go" data-arg="login">${ico('out')}</button></div>
  <div class="shell"><nav class="pane" aria-label="Modules">${NAV.map(n => n === '-' ? '<div class="sep"></div>' : n === 'grow' ? '<div class="grow"></div>' : allow.includes(n[0]) ? `<button class="navi" title="${n[1]}" aria-label="${n[1]}"${n[0] === screen ? ' aria-current="page"' : ''} data-act="go" data-arg="${n[0]}">${ico(n[2])}</button>` : '').join('')}</nav><main class="content">${html}</main></div></div>`;
}

/* ---------- components sheet ---------- */
const kit = {
  Button: () => `<div class="kit"><div class="card p row">${btn('Primary', { filled:true })}${btn('Standard')}${btn('Small', { sm:true })}${btn('Disabled', { filled:true, disabled:true })}${btn('Add', { icon:'plus' })}<button class="iconbtn" aria-label="Search">${ico('search')}</button></div></div>`,
  TextField: () => `<div class="kit"><div class="card p stack s">${field('Full name', 'Customer name')}${field('Service', 'Keratin Treatment', { options:SERVICES.map(s => s.name) })}${field('Notes', 'Additional information', { area:true })}<label class="input">${ico('search')}<input placeholder="Phone, customer ID or name" aria-label="Search"></label></div></div>`,
  Controls: () => `<div class="kit"><div class="card p stack"><label class="check"><input type="checkbox" checked>Marketing consent</label><label class="check"><input type="checkbox">Photo consent</label><div class="row">${sw('auto.a', S.auto.a, 'Reminders')}${sw('auto.e', S.auto.e, 'Return reminders')}</div>${picks('method', ['Cash','Card','Bank'], S.method)}${tabs('form', ['Hair','Skin'], S.form)}</div></div>`,
  StatusChip: () => `<div class="kit"><div class="card p stack s"><span class="strong">Appointment</span><div class="row">${['Booked','Confirmed','Arrived','In progress','Completed','Cancelled','No-show'].map(s => chip(s)).join('')}</div></div><div class="card p stack s"><span class="strong">Stock, payroll, payment</span><div class="row">${['In stock','Low','Expiring','Draft','Approved','Paid','Partial','Expired'].map(s => chip(s)).join('')}</div></div></div>`,
  StatTile: () => `<div class="kit">${stat('Sales', rs(DAY.sales), '4 completed services', 'money', 'success')}${stat('Low stock', 3, 'Items at or below minimum', 'warning', 'error')}</div>`,
  InfoBar: () => `<div class="kit"><div class="stack s">${info('success', 'Available', 'No overlap for the selected staff.')}${info('warning', 'Low stock', 'Conditioner is below its minimum.')}</div><div class="stack s">${info('error', 'Schedule conflict', 'Nadeesha already has a booking.')}${info('info', 'Consent filter', 'Only consenting customers receive offers.')}</div></div>`,
  Dialog: () => `<div class="kit"><div class="dialog"><div class="dbody stack s"><h3 class="sub" style="margin:0">Cancel appointment</h3><div>Customer F · 16:00. The advance of ${rs(4000)} stays on the customer's account.</div>${field('Reason', 'Customer asked to move the date')}</div><div class="dfoot">${btn('Keep booking')}${btn('Cancel appointment', { filled:true })}</div></div></div>`,
  DataTable: () => `<div class="kit" style="grid-template-columns:1fr"><div class="card scrollx">${table(['Invoice','Service','Staff','>Total'], BILLS.map(b => [b.no, b.svc, b.staff, rs(b.total)]), ['Total','','',rs(DAY.sales)])}</div></div>`,
  NavRail: () => `<div class="kit"><div class="card" style="display:flex;height:520px"><nav class="pane" aria-label="Modules">${NAV.slice(1).map((n, i) => n === '-' ? '<div class="sep"></div>' : n === 'grow' ? '<div class="grow"></div>' : `<button class="navi" aria-label="${n[1]}"${i === 1 ? ' aria-current="page"' : ''}>${ico(n[2])}</button>`).join('')}</nav><div class="pad stack s">${NAV.slice(1).filter(Array.isArray).map(n => `<div class="row">${ico(n[2])}${n[1]}</div>`).join('')}</div></div></div>`
};

/* ---------- diagrams ---------- */
const node = (t, d, hot) => `<div class="node${hot ? ' hot' : ''}"><div class="strong">${t}</div><div class="cap">${d}</div></div>`;
const layer = (t, list) => `<div class="layer"><h4>${t}</h4><div class="boxes">${list.map(x => node(x[0], x[1], x[2])).join('')}</div></div>`;
const diagrams = {
  architecture: () => `<div class="diag">${layer('Devices', [['Salon computer','Reception and manager'],['iPad / tablet','Consultations and signatures'],['Mobile phone','Therapist day view, owner dashboard']])}<div class="arrow">↓ secure HTTPS ↓</div>
    ${layer('Web application (one responsive app)', [['Sign-in and roles','Individual logins'],['Operations','Customers, forms, bookings, billing'],['People','Attendance, commission, payroll'],['Stock and costing','Recipes, movements, alerts'],['Marketing and reports','Offers, messages, P&L']])}<div class="arrow">↓ one set of business rules ↓</div>
    ${layer('Server', [['API and permissions','Checks every request',true],['Service completion','One all-or-nothing transaction',true],['Scheduled jobs','Reminders, birthdays, expiry, backups']])}<div class="arrow">↓</div>
    <div class="cols even">${layer('Data', [['Central database','All records, linked'],['File storage','Photos, signatures, PDFs'],['Daily backups','Restore tested']])}${layer('Outside services', [['WhatsApp Business provider','Approved templates'],['SMS gateway','Fallback and reminders']])}</div></div>`,
  workflow: () => { const st = [['1. Customer arrives','Search by phone or register'],['2. Consultation','Hair or skin form, consent'],['3. Booking and staff','Service, one or more employees'],['4. Service done','Actual products and quantities'],['5. Confirm completion','One button, one transaction',true],['6. Payment','Cash, card, bank; balance'],['7. History saved','On the customer profile'],['8. Daily closing','Sales, expenses, stock, attendance']];
    return `<div class="diag stack"><div class="boxes" style="grid-template-columns:repeat(4,minmax(0,1fr))">${st.map(x => node(x[0], x[1], x[2])).join('')}</div><div class="arrow">When step 5 is confirmed the system updates all of these together ↓</div>${layer('Automatic results', [['Stock','Movements written, balance lowered'],['Product cost','Unit cost frozen on the record'],['Commission','One line per employee'],['Revenue','Added to invoice and reports'],['Low-stock alert','If at or below minimum'],['Follow-up','After-care and return reminder queued']])}</div>`; },
  data: () => { const E = [
    ['customers',['<em>PK</em> id','code, full_name','phone (unique)','birthday, notes']],
    ['consultations',['<em>PK</em> id','<em>FK</em> customer_id','<em>FK</em> employee_id','type, answers, signed_at']],
    ['appointments',['<em>PK</em> id','<em>FK</em> customer_id','starts_at, ends_at','status, instructions']],
    ['appointment_services',['<em>PK</em> id','<em>FK</em> appointment_id','<em>FK</em> service_id','price, discount, status']],
    ['service_staff',['<em>FK</em> appointment_service_id','<em>FK</em> employee_id','role, rule_type','share, commission_amount']],
    ['service_usage',['<em>FK</em> appointment_service_id','<em>FK</em> product_id','quantity','unit_cost (frozen)']],
    ['employees',['<em>PK</em> id','code, name, position','basic_salary','status']],
    ['attendance',['<em>FK</em> employee_id','work_date','check_in, check_out','status, overtime_min']],
    ['payroll_lines',['<em>FK</em> period_id','<em>FK</em> employee_id','basic, commission','allow, deduct, net']],
    ['services',['<em>PK</em> id','name, category','price, duration','active']],
    ['service_products',['<em>FK</em> service_id','<em>FK</em> product_id','expected_qty','']],
    ['products',['<em>PK</em> id','name, brand, unit','avg_cost, sale_price','min_stock']],
    ['stock_movements',['<em>FK</em> product_id, batch_id','type, quantity (+/-)','unit_cost','reference, user, time']],
    ['invoices',['<em>PK</em> id','<em>FK</em> customer_id','total, discount','status']],
    ['payments',['<em>FK</em> invoice_id / appointment_id','method, amount','kind (advance, refund)','received_at']],
    ['promotions',['<em>PK</em> id','name, price','starts_on, ends_on','rules']],
    ['messages',['<em>FK</em> customer_id','<em>FK</em> template_id','channel, status','sent_at']],
    ['audit_log',['<em>FK</em> user_id','action, table, record_id','old, new','at']]];
    return `<div class="diag"><div class="boxes" style="grid-template-columns:repeat(auto-fill,minmax(210px,1fr))">${E.map(e => `<div class="entity"><h4>${e[0]}</h4><ul>${e[1].map(f => `<li>${f || '&nbsp;'}</li>`).join('')}</ul></div>`).join('')}</div><div class="cap" style="margin-top:12px">Core tables. The full list and rules are in the Database page.</div></div>`; }
};

/* ---------- mounting and events ---------- */
function mount(sel, view) {
  const root = typeof sel === 'string' ? document.querySelector(sel) : sel;
  S = fresh();
  if (screens[view]) S.screen = view;
  const theme = () => document.documentElement.getAttribute('data-theme') || 'light';
  const seg = (label, key, list, cur) => `<div><span class="cap">${label}</span><div class="seg">${list.map(x => `<button aria-pressed="${x[0] === cur}" data-act="${key}" data-arg="${x[0]}">${x[1]}</button>`).join('')}</div></div>`;
  function draw() {
    let html;
    if (view === 'prototype') {
      const list = [['login','Login'], ...NAV.filter(Array.isArray).filter(n => ACCESS[S.role].includes(n[0])).map(n => [n[0], n[1]])];
      const cur = S.screen === 'login' || ACCESS[S.role].includes(S.screen) ? S.screen : ACCESS[S.role][0];
      html = `<div class="sm-demo"><div class="demobar">${seg('Theme', 'theme', [['light','Light'],['dark','Dark'],['plum','Plum night']], theme())}${seg('Signed in as', 'roleset', Object.keys(ACCESS).map(r => [r, r]), S.role)}</div><div class="demobar">${seg('Screen', 'go', list, cur)}</div>${app()}</div>`;
    } else if (view === 'login') html = screens.login();
    else if (view === 'myday') html = `<div class="sm-demo"><div class="phone"><div class="titlebar"><span class="wordmark">Salon <b>Marian</b></span><span class="spacer"></span><span class="role">Therapist</span></div>${screens.myday()}</div></div>`;
    else if (screens[view]) html = `<div class="sm-demo">${app()}</div>`;
    else if (kit[view]) html = kit[view]();
    else html = diagrams[view]();
    const y = window.scrollY;
    root.innerHTML = html;
    window.scrollTo(0, y);
  }
  root.addEventListener('click', ev => {
    const el = ev.target.closest('[data-act]');
    if (!el || el.disabled) return;
    const a = el.dataset.act, v = el.dataset.arg;
    if (a === 'go') { S.screen = v; S.dialog = false; }
    else if (a === 'set') { const [k, x] = v.split('|'); S[k] = x; if (k === 'seg' || k === 'tpl' || k === 'chan') S.sent = false; }
    else if (a === 'toggle') { const [k, x] = v.split('.'); if (x) S[k][x] = !S[k][x]; else S[k] = !S[k]; if (k === 'consent') S.saved = false; }
    else if (a === 'who') S.who[v] = !S.who[v];
    else if (a === 'clearwho') S.who = {};
    else if (a === 'cust') S.cust = +v;
    else if (a === 'emp') S.emp = +v;
    else if (a === 'svc') { S.svc = +v; S.qty = null; }
    else if (a === 'pkg') S.pkg[v] = !S.pkg[v];
    else if (a === 'approve') S.payroll = 'Approved';
    else if (a === 'complete') { S.done = true; S.dialog = true; }
    else if (a === 'close') S.dialog = false;
    else if (a === 'roleset') { S.role = v; if (S.screen !== 'login' && !ACCESS[v].includes(S.screen)) S.screen = ACCESS[v][0]; }
    else if (a === 'theme') document.documentElement.setAttribute('data-theme', v);
    draw();
  });
  root.addEventListener('change', ev => {
    const el = ev.target.closest('[data-input]');
    if (!el) return;
    const k = el.dataset.input, v = Math.max(0, Number(el.value) || 0);
    if (k === 'qty') { S.qty = S.qty || SERVICES[S.svc].recipe.map(r => r[1]); S.qty[el.dataset.arg] = v; }
    else S[k] = v;
    draw();
  });
  draw();
}

window.SalonMarian = { mount, figures: { DAY, MONTH, STAFF, commission, netPay, recipeCost, SERVICES, STOCK, BILLS } };
})();
