// The pretend game behind the tests in this folder. run.swift runs them in Safari's engine with the real page script.
// real('key', 'Space') is a real key press, also with Option+, Control+, Command+ or Shift+ in front, or Held+ for a key held down. real('press', a list),
// real('entry', an entry) and real('menu', an item) are what VoiceOver does on that name, and real('read', a list) is what it
// says there. run.swift does them from outside the page. press() below only imitates a key.
var LOG = [], ERRORS = [], WAY = 'key', REFUSE = false, SLOW = 15, GAME = { db: 0, sub: 0, mark: -1, ti: 0, tir: 1, cell: 0, man: 'Silva', actions: null, pay: 2400 };
var SIZES = ['Small database', 'Medium database', 'Large database', 'Custom database'], PLAYERS = [15000, 30000, 60000, 0];
// Every text the page hands VoiceOver, and whether it cuts in.
var TOLD = [], tell = Document.prototype.ariaNotify;
if (tell) { Document.prototype.ariaNotify = function (t, o) { TOLD.push([t, o && o.interrupt]); return tell.apply(this, arguments); }; }
window.addEventListener('error', function (e) { ERRORS.push(e.message); });
window.addEventListener('unhandledrejection', function (e) { ERRORS.push(String(e.reason)); });

// --- the pretend game ---
function entries(names, now, extra) {
  return names.map(function (n, i) { return '<option value="' + i + '"' + (extra && extra[i] || '') + (i === now ? ' selected' : '') + '>' + n + '</option>'; }).join('');
}
function closed(id, label, shown, more) { return '<p><select id="' + id + '"' + (more || '') + ' data-dd="1" aria-label="' + label + '"><option selected>' + shown + '</option></select></p>'; }
function tactic(id, label, now, more) {
  return '<p><select id="' + id + '" data-ti="1"' + more + ' data-ti-names=\'["Short","Mixed","Long"]\' data-ti-longs=\'["Short, keep it close","Mixed, vary it","Long, hit it early"]\' aria-label="' + label + '">'
    + '<option selected>' + (['Short', 'Mixed', 'Long'][now] || '') + '</option></select></p>';
}
function wage() { return '£' + GAME.pay.toLocaleString('en') + ' p/w'; }
function bodyHtml() {
  var off = '<p><select id="off"' + (GAME.open ? ' data-dd="1"' : ' disabled') + ' aria-label="Currency"><option selected>' + (GAME.money || 'Euro') + '</option></select></p>';
  if (GAME.only) { return off; }
  if (GAME.actions !== null) { return actionsHtml(); }
  return '<h1 tabindex="-1">Advanced Setup</h1><p><button id="shut" data-dialog-close="1" onclick="LOG.push(\'/dialog closed\')">Close</button></p>' + (GAME.above || '') + closed('db', GAME.name || 'Database size', SIZES[GAME.db]) + '<p id="count">' + PLAYERS[GAME.db] + ' players</p>'
    + closed('menu', 'More', 'More') + closed('sub', 'Selection', ['Rest', 'Role'][GAME.sub]) + closed('place', 'Place of birth', 'Riyadh') + closed('long', 'Nation', 'Albania') + closed('some', 'Actions', 'Actions') + closed('none', 'Staff actions', 'Staff actions') + closed('one', 'Report', 'Report') + off
    + closed('pay', 'Wage', wage()).replace('</p>', ' <button type="button" id="pay_dn" onclick="step(\'pay\',-1)">decrease</button> <button type="button" id="pay_up" onclick="step(\'pay\',1)">increase</button></p>')
    + tactic('ti', 'Passing', GAME.ti, ' data-ti-cur="' + GAME.ti + '"') + tactic('tir', 'Tempo', GAME.tir, ' data-ti-remote="1"')
    + '<p><select id="move" data-spmove="1" aria-label="Move A1"><option selected value="">Near post</option><option value="m1" data-h="Far post">Far post</option></select></p>'
    + '<table><tr><th>Player</th><td>' + closed('cell', 'Bench slot', ['Choose', 'Bench 1'][GAME.cell]) + '</td></tr><tr><th>Goalkeeper</th><td>' + closed('swap', 'Replace player, ' + GAME.man, GAME.man, ' data-fm-player-change="1"') + '</td></tr></table>'
    + '<p><button id="card" aria-expanded="false">Player card</button></p><div id="card-panel" class="fm-player-panel"></div><p><button id="other">Next</button></p>'
    + '<p><button id="p1" aria-haspopup="menu">Player A, Alt I for more info</button> <button id="p2" aria-haspopup="menu">Player B</button></p>'
    + '<p><button id="mark">Portal, Ctrl 1</button> <button id="go" data-fm-continue="1">Continue</button> <input id="name" aria-label="First name" value="one two three"> <input id="fixed" aria-label="Shortcut" value="one two three" readonly></p>'
    + '<table id="pitch" aria-label="Formation. Arrow keys move between players; Enter for options."><tr><td>Keeper</td></tr></table>';
}
// The actions of an item. A level is a page of its own, and its place is in the token.
var ACTIONS = { '': [['done', 'Close menu', ' data-fm-menu-first data-fm-menu-close'], ['report', 'Report', ''], ['squad', 'Squad', ' aria-haspopup="true" data-fm-folder="1"']], '1': [['up', 'Back', ' data-fm-menu-back'], ['done', 'Close menu', ' data-fm-menu-close'], ['first', 'First team', ''], ['b', 'B team', '']] };
function actionsHtml() {
  return '<ul role="menu" data-fm-menu aria-label="Actions">' + ACTIONS[GAME.actions].map(function (a, i) { return '<li role="none"><button type="button" role="menuitem" tabindex="' + (i ? -1 : 0) + '" id="' + a[0] + '" onclick="act(\'' + a[0] + '\')"' + a[2] + '>' + a[1] + '</button></li>'; }).join('') + '</ul>';
}
// a country, then a first letter, then a place, as the game does it
var COUNTRIES = Array.from({ length: 220 }, function (_, i) { return i === 172 ? 'Saudi Arabia, submenu' : 'Country ' + i + ', submenu'; });
var LETTERS = Array.from('ABDHJKMQRT').map(function (c) { return c + ', submenu'; });
function deeper(names) { return names.map(function () { return ' data-sub="1"'; }); }
var ANSWERS = {
  '/body': bodyHtml,
  '/dropdown/open': function (q) {
    if (REFUSE) { return 'That list is not available right now.'; }
    return { db: entries(SIZES, GAME.db), menu: entries(['Set all', 'Clear'], -1), cell: entries(['Choose', 'Bench 1'], GAME.cell), swap: entries(['3 of 5 substitutions left', 'Costa', 'Ramos'], -1, [' disabled']), some: entries(['Sell', 'Loan'], -1, [' disabled']), none: entries(['Sell', 'Loan'], -1, [' disabled', ' disabled']), one: entries(['Send'], -1), pay: entries(['Send'], -1), off: entries(['Euro', 'Pound'], 0), place: entries(COUNTRIES, 172, deeper(COUNTRIES)), sub: entries(['Rest', 'Role, submenu'], GAME.sub, ['', ' data-sub="1"']),
      long: entries(['Albania', 'Brazil'], GAME.far ? -1 : 0) + '<option data-more="1">Load more, showing 2 of 4</option>' }[q.get('id')];
  },
  '/dropdown/more': function () { return REFUSE ? 'That list is not available right now.' : '<option value="2">Chile</option><option value="3"' + (GAME.far ? ' selected' : '') + '>Denmark</option>'; },
  '/dropdown/expand': function (q) {
    if (REFUSE) { return 'The submenu did not open.'; }
    if (q.get('id') === 'place') { return q.get('path') ? entries(['Makkah', 'Medina'], -1) : entries(LETTERS, 8, deeper(LETTERS)); }
    if (q.get('id') === 'card') { return q.get('path') ? entries(['Under 19', 'Under 18'], -1) : entries(['Bench', 'Reserves', 'Youth, submenu'], 0, ['', '', ' data-sub="1"']); }
    return entries(['Defender', 'Midfielder'], GAME.mark, GAME.shut);
  },
  '/dropdown/collapse': function () { return GAME.gone || 'Submenu closed.'; },
  '/dropdown/close': function () { return 'Dropdown closed.'; },
  '/dropdown/select': function (q) { if (GAME.no) { return GAME.no; } if (q.get('id') === 'db') { GAME.db = Number(q.get('index')); return SIZES[GAME.db] + ' selected'; } if (q.get('id') === 'cell') { GAME.cell = Number(q.get('index')); } if (q.get('id') === 'swap') { GAME.man = ['', 'Costa', 'Ramos'][q.get('index')]; return GAME.man + ' selected'; } if (q.get('id') === 'sub') { GAME.sub = q.get('path') ? 1 : 0; } return 'Entry selected'; },
  '/player/panel': function () { return '<p><select data-dd="1" data-player-sub="1" data-card="card" data-index="2" aria-label="Squad"><option selected>Squad</option></select></p>'; },
  '/teaminstructions/remotestate': function () { return 'idx:' + GAME.tir; },
  '/teaminstructions/set': function (q) { if (GAME.no) { return GAME.no; } GAME.ti = Number(q.get('opt')); return 'ok'; },
  '/teaminstructions/remoteset': function (q) { if (GAME.no) { return GAME.no; } GAME.tir = Number(q.get('opt')); return 'ok'; },
  '/step': function (q) { GAME.pay += 100 * Number(q.get('dir')); return wage(); },
  '/describe': function (q) { return { p1: 'Striker, 27 years old', mark: "Separate from the companion's Ctrl shortcuts." }[q.get('id')]; },
  '/history': function (q) { if (GAME.place) { GAME.place += q.get('dir') === 'back' ? -1 : 1; send('/events', 'screen', 'screen' + GAME.place); } return ''; },
  '/continue/press': function () { return GAME.halt || ''; },
  '/save': function () { return 'Saving'; }, '/continue': function () { return 'Continue, Monday 09:00'; },
  '/contextmenu': function () { if (GAME.menus) { GAME.actions = ''; return 'Opened menu'; } },
  '/activate': function (q) { var level = { squad: '1', up: '' }[q.get('id')]; if (GAME.actions !== null) { GAME.actions = level === undefined ? null : level; return ''; } return REFUSE ? 'That move is not possible' : 'Moved A1 to Far post'; }
};
var BUSY = 0;   // answers still to come
window.fetch = function (u) {
  var url = new URL(u, 'http://x'); LOG.push(url.pathname + url.search); BUSY++;
  var answer = ANSWERS[url.pathname], text = answer ? answer(url.searchParams) : '';
  return new Promise(function (done, lost) { setTimeout(function () { BUSY--; if (GAME.lost === url.pathname) { lost(new TypeError('Load failed')); return; } done(new Response(text, { headers: { 'X-FM-Token': 'screen' + (GAME.place || 1) + (GAME.actions === null ? '' : '%1Fmenu:' + GAME.actions + ':'), 'X-FM-Title': 'Advanced%20Setup', 'X-FM-History-Index': String(GAME.place || 3) } })); }, url.pathname === '/body' && GAME.slow || SLOW); });
};
// What the game sends by itself. send('/said', 'message', 'Messages') is the mod saying the title of a screen.
var STREAMS = {};
window.EventSource = function (url) { var on = STREAMS[url] = {}; this.addEventListener = function (type, f) { on[type] = f; }; this.close = function () {}; };
function send(url, type, text) { STREAMS[url][type]({ type: type, data: text }); }

// --- the player ---
var REAL = [], DONE = {}, ASKED = 0;
function real(what, on) { return new Promise(function (r) { DONE[++ASKED] = r; REAL.push([ASKED, what, on]); }); }
var focusNow = Object.getOwnPropertyDescriptor(Document.prototype, 'activeElement').get;
function at() { var n = focusNow.call(document); return n.tagName === 'OPTION' ? 'entry ' + n.text : n.id || n.tagName; }
function el(id) { return document.getElementById(id); }
// Without a time it waits until nothing has been going on for a while, however busy the Mac is.
async function wait(ms) {
  if (ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
  for (var end = Date.now() + 5000, quiet = 0; quiet < 8 && Date.now() < end; quiet = BUSY || FM.core.refreshing ? 0 : quiet + 1) { await wait(15); }
}
async function until(ready, what) { for (var end = Date.now() + 3000; Date.now() < end; await wait(10)) { if (ready()) { return; } } throw new Error('never happened: ' + what); }
function asked() { return LOG.filter(function (u) { return !/^\/(speak|body)/.test(u); }); }
function sent(route) { return LOG.filter(function (u) { return u.split('?')[0] === route; }); }
function names(s) { return Array.from(s.options).map(function (o) { return o.text; }); }
function shown(s) { return s.selectedIndex < 0 ? '' : s.options[s.selectedIndex].text; }
function isOpen(s) { return s.matches(':open'); }
function same(actual, expected, what) { if (JSON.stringify(actual) !== JSON.stringify(expected)) { throw new Error(what + ': expected ' + JSON.stringify(expected) + ', got ' + JSON.stringify(actual)); } }
// Imitates a key on a closed list and says whether Safari gets to act on it too.
function press(s, code, more) {
  var e = new KeyboardEvent('keydown', Object.assign({ code: code, key: code === 'Space' ? ' ' : code.replace(/^Key(.)$/, function (_, c) { return c.toLowerCase(); }), bubbles: true, cancelable: true }, more));
  s.dispatchEvent(e); return !e.defaultPrevented;
}
// Opens a list with one press: Space, or VoiceOver's own press, which needs no focus and gives the page no key.
async function open(get, stay) {
  if (!stay || WAY === 'key') { get().focus(); }
  await (WAY === 'key' ? real('key', 'Space') : real('press', get().getAttribute('aria-label')));
}
// Picks an entry of the open list: goes there with the arrows and presses Return, or presses it with VoiceOver.
async function pick(get, name) {
  function index() { return names(get()).findIndex(function (n) { return n.indexOf(name) === 0; }); }
  await until(function () { return index() >= 0; }, '"' + name + '" in the list'); await wait(30);
  same(isOpen(get()), true, 'list still open'); same(at().slice(0, 5), 'entry', 'focus');
  if (WAY === 'voiceover') { await real('entry', names(get())[index()]); return; }
  for (var n = 0; n < 40 && at() !== 'entry ' + names(get())[index()]; n++) { await real('key', focusNow.call(document).index < index() ? 'ArrowDown' : 'ArrowUp'); }
  same(at(), 'entry ' + names(get())[index()], 'arrows went to'); await real('key', 'Enter');
}
// Closes an open list without a pick: Escape, or VoiceOver's press on the list itself. (The older view ignores Escape there.)
async function leave(get) { await (WAY === 'key' ? real('key', 'Escape') : real('press', get().getAttribute('aria-label'))); await wait(); }
async function choose(get, name, stay) { await open(get, stay); await pick(get, name); }
function list(id) { return function () { return el(id); }; }
// Waits until the open list has other entries, and gives the page a moment to put the focus on one.
async function next(get, first) { await until(function () { return names(get())[0] === first; }, 'a list that starts with "' + first + '"'); await wait(30); }
async function start(game) { Object.assign(GAME, game); FM.core.refresh(true); await wait(); LOG = []; }

// --- the tests ---
var TESTS = {}, PLAN = [], RESULT = '';   // PLAN: name, way, with the Mac part
function tests(ways, mac, all) { Object.keys(all).forEach(function (n) { TESTS[n] = all[n]; ways.forEach(function (w) { PLAN.push([n, w, mac]); }); }); }
function plan() { return PLAN; }
async function runOne(name, way) {
  WAY = way; var heard = 0; document.addEventListener('focusin', function () { heard++; }); await wait(60); el('db').focus(); await wait(20);
  if (!heard) { RESULT = 'this page hears nothing about focus'; return; }
  document.activeElement.blur(); await wait(60); LOG = []; TOLD = [];
  try { await TESTS[name](); RESULT = ERRORS.length ? 'script error: ' + ERRORS.join(' | ') : 'ok'; } catch (e) { RESULT = String(e.message || e); }
}
