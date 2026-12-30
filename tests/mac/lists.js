// Lists on a Mac. game.js explains how these run.

// --- picks ---
tests(['key', 'voiceover'], true, {
  'a picked entry goes to the game': async function () {
    await choose(list('db'), 'Large'); await wait(); same(sent('/dropdown/select'), ['/dropdown/select?path=&index=2&id=db'], 'sent'); same(el('count').textContent, '60000 players', 'page');
  },
  'the first entry goes to the game when another is current': async function () {
    await start({ db: 2 }); await choose(list('db'), 'Small'); await wait(); same(sent('/dropdown/select'), ['/dropdown/select?path=&index=0&id=db'], 'sent'); same(el('count').textContent, '15000 players', 'page');
  },
  'a list can be used again without leaving it': async function () {
    await choose(list('db'), 'Medium'); await wait(); await choose(list('db'), 'Large', true); await wait(); same(el('count').textContent, '60000 players', 'page');
  },
  'loading can be tried again after the game refused it': async function () {
    REFUSE = true; await open(list('db')); await wait(); same([shown(el('db')), sent('/dropdown/open').length], ['Small database', 1], 'shown, times asked'); REFUSE = false;
    await leave(list('db')); await choose(list('db'), 'Large', true); await wait(); same(el('count').textContent, '60000 players', 'page');
  },
  'a list that has just become available can be used': async function () {
    await start({ only: true }); same(names(el('off')), ['Euro'], 'entries before'); GAME.open = true; FM.core.refresh(); await wait(); await choose(list('off'), 'Pound'); await wait(); same(sent('/dropdown/select'), ['/dropdown/select?path=&index=1&id=off'], 'sent');
  },
  'a tactics list can be used again without leaving it': async function () {
    await choose(list('ti'), 'Mixed'); await wait(); same(names(el('ti')), ['Mixed'], 'entries'); await choose(list('ti'), 'Long', true); await wait(); same(GAME.ti, 2, 'game');
    await choose(list('tir'), 'Long'); await wait(); same(names(el('tir')), ['Long'], 'entries'); await choose(list('tir'), 'Mixed', true); await wait(); same(GAME.tir, 1, 'game');
  },
  'an extra Return out of habit sends nothing more': async function () {
    await choose(list('db'), 'Large'); await real('key', 'Enter'); await wait(); same([sent('/dropdown/select').length, sent('/dropdown/open').length], [1, 1], 'sizes sent, times loaded');
    await choose(list('ti'), 'Mixed'); await real('key', 'Enter'); await wait(); same(sent('/teaminstructions/set').length, 1, 'instructions sent');
    await choose(list('move'), 'Far post'); await real('key', 'Enter'); await wait(); same(sent('/activate').length, 1, 'moves sent');
  },
  'the first entry of a menu with nothing chosen goes to the game': async function () {
    await choose(list('menu'), 'Set all'); await wait(); same(sent('/dropdown/select'), ['/dropdown/select?path=&index=0&id=menu'], 'sent');
  },
  'a team instruction goes to the game': async function () { await choose(list('ti'), 'Mixed'); await wait(); same([sent('/teaminstructions/set').length, GAME.ti], [1, 1], 'times sent, game'); },
  'the first team instruction goes to the game when none is current': async function () { await start({ ti: -1 }); await choose(list('ti'), 'Short'); await wait(); same([sent('/teaminstructions/set').length, GAME.ti], [1, 0], 'times sent, game'); },
  'a team instruction that is read from the game first goes there': async function () { await choose(list('tir'), 'Short'); await wait(); same([sent('/teaminstructions/remoteset').length, GAME.tir], [1, 0], 'times sent, game'); },
  'a set-piece move goes to the game, also after a refusal': async function () {
    REFUSE = true; await choose(list('move'), 'Far post'); await wait(); REFUSE = false; await choose(list('move'), 'Far post'); await wait(); same(sent('/activate').map(function (u) { return u.split('&')[0]; }), ['/activate?id=m1', '/activate?id=m1'], 'sent');
  },
  'a substitution goes to the game, and the list starts on the first player': async function () {
    await open(list('swap')); await until(function () { return names(el('swap')).length === 3; }, 'entries'); await wait(30); same(at(), 'entry Costa', 'focus'); await pick(list('swap'), 'Ramos'); await wait();
    same([sent('/dropdown/select'), names(el('swap')), el('swap').getAttribute('aria-label')], [['/dropdown/select?path=&index=2&id=swap'], ['Ramos'], 'Replace player, Ramos'], 'sent, shown, name');
    await choose(list('swap'), 'Costa'); await wait(); same([sent('/dropdown/select').length, names(el('swap'))], [2, ['Costa']], 'the next one: times sent, shown');
  },
  'a list on a player card goes to the game': async function () {
    fmplayer('card'); await wait(); await choose(function () { return document.querySelector('#card-panel select'); }, 'Reserves'); await wait(); same(sent('/dropdown/select'), ['/dropdown/select?path=2&index=1&id=card'], 'sent');
  }
});
// --- entries that lead further: a second level, or the rest of a long list ---
tests(['key', 'voiceover'], true, {
  'the next entries come up in the same open list': async function () {
    await choose(list('sub'), 'Role'); await next(list('sub'), 'Defender');
    same([isOpen(el('sub')), names(el('sub')), at(), document.querySelectorAll('select[data-chain]').length], [true, ['Defender', 'Midfielder'], 'entry Defender', 0], 'open, entries, focus, other lists');
    await pick(list('sub'), 'Midfielder'); await wait(); same([sent('/dropdown/expand'), sent('/dropdown/select')], [['/dropdown/expand?path=&index=1&id=sub'], ['/dropdown/select?path=1&index=1&id=sub']], 'asked, sent');
    same([isOpen(el('sub')), names(el('sub')), at()], [false, ['Role'], 'sub'], 'afterwards: open, entries, focus');
  },
  'the first of the next entries goes to the game, also when the game marks it as the current one': async function () {
    for (var mark of [-1, 0]) { await start({ sub: 0, mark: mark }); await choose(list('sub'), 'Role'); await next(list('sub'), 'Defender'); await pick(list('sub'), 'Defender'); await wait(); same([sent('/dropdown/select'), sent('/dropdown/close').length], [['/dropdown/select?path=1&index=0&id=sub'], 0], 'marked ' + mark + ': sent, closed without a pick'); }
  },
  'three levels in one go': async function () {
    await choose(list('place'), 'Saudi Arabia'); await next(list('place'), 'A, submenu'); same([names(el('place')).length, at()], [10, 'entry R, submenu'], 'letters, focus'); await pick(list('place'), 'M,'); await next(list('place'), 'Makkah'); await pick(list('place'), 'Medina'); await wait();
    same([sent('/dropdown/open').length, sent('/dropdown/expand'), sent('/dropdown/select')], [1, ['/dropdown/expand?path=&index=172&id=place', '/dropdown/expand?path=172&index=6&id=place'], ['/dropdown/select?path=172.6&index=1&id=place']], 'times opened, asked, sent');
  },
  'a level that holds the current entry opens too': async function () { await start({ sub: 1 }); await choose(list('sub'), 'Role, submenu'); await next(list('sub'), 'Defender'); same([isOpen(el('sub')), at()], [true, 'entry Defender'], 'open, focus'); },
  '"Load more" adds the rest and goes on with the first new entry': async function () {
    await choose(list('long'), 'Load more'); await until(function () { return names(el('long')).length === 4; }, 'the rest'); await wait(30); same([isOpen(el('long')), names(el('long')), at(), shown(el('long'))], [true, ['Albania', 'Brazil', 'Chile', 'Denmark'], 'entry Chile', 'Albania'], 'open, entries, focus, ticked');
    await pick(list('long'), 'Chile'); await wait(); same(sent('/dropdown/select'), ['/dropdown/select?path=&index=2&id=long'], 'sent');
    await start({ far: true }); await choose(list('long'), 'Load more'); await until(function () { return names(el('long')).length === 4; }, 'the rest'); await wait(30); same([at(), shown(el('long'))], ['entry Chile', 'Denmark'], 'when the current entry is among the rest: focus, ticked'); await leave(list('long'));
  },
  'a list on a player card leads further too': async function () {
    var get = function () { return document.querySelector('#card-panel select'); }; fmplayer('card'); await wait(); await choose(get, 'Youth'); await next(get, 'Under 19'); await pick(get, 'Under 18'); await wait();
    same([sent('/dropdown/expand'), sent('/dropdown/select')], [['/dropdown/expand?path=&index=2&id=card', '/dropdown/expand?path=2&index=2&id=card'], ['/dropdown/select?path=2.2&index=1&id=card']], 'asked, sent');
  },
  'VoiceOver is never sent away while the next entries come': async function () {
    for (var [id, entry, first, count] of [['sub', 'Role', 'Defender', 2], ['long', 'Load more', 'Albania', 4]]) {
      await open(list(id)); await until(function () { return names(el(id)).length > 1; }, 'entries'); await wait(30); var seen = [], timer = setInterval(function () { if (seen[seen.length - 1] !== at()) { seen.push(at()); } }, 1);
      await pick(list(id), entry); await until(function () { return names(el(id))[0] === first && names(el(id)).length === count; }, 'next entries'); await wait(60); clearInterval(timer); same(seen.every(function (a) { return a.indexOf('entry ') === 0; }), true, id + ' (focus was on ' + seen + ')'); await leave(list(id));
    }
  },
  'a level the game refuses leaves the list as it is, and it can be tried again': async function () {
    for (var [id, entry, count, why] of [['sub', 'Role', 2, 'The submenu did not open.'], ['long', 'Load more', 3, 'That list is not available right now.']]) {
      await open(list(id)); await until(function () { return names(el(id)).length === count; }, 'entries'); await wait(30); REFUSE = true; TOLD = []; await pick(list(id), entry); await wait(); same([isOpen(el(id)), names(el(id)).length, at().slice(0, 5), TOLD], [true, count, 'entry', [[why, 'none']]], id + ' refused: open, entries, focus, said');
      REFUSE = false; await pick(list(id), entry); await until(function () { return names(el(id)).length === { sub: 2, long: 4 }[id] && names(el(id)).indexOf(names(el(id)).find(function (n) { return n.indexOf(entry) === 0; })) < 0; }, id + ': next entries'); await leave(list(id));
    }
  },
  'pressed again while the next entries load, it asks once': async function () {
    await open(list('sub')); await until(function () { return names(el('sub')).length === 2; }, 'entries'); await wait(30); SLOW = 1200; await pick(list('sub'), 'Role'); await pick(list('sub'), 'Role'); await next(list('sub'), 'Defender');
    same([sent('/dropdown/expand').length, isOpen(el('sub')), names(el('sub')), at()], [1, true, ['Defender', 'Midfielder'], 'entry Defender'], 'times asked, open, entries, focus');
  },
  'another entry can be picked while the next entries load': async function () {
    await start({ sub: 1 }); await open(list('sub')); await until(function () { return names(el('sub')).length === 2; }, 'entries'); await wait(30); SLOW = 1200; await pick(list('sub'), 'Role'); SLOW = 15; await pick(list('sub'), 'Rest'); await wait();
    same([sent('/dropdown/select'), isOpen(el('sub')), names(el('sub')), at()], [['/dropdown/select?path=&index=0&id=sub'], false, ['Rest'], 'sub'], 'sent, open, entries, focus');
  },
  'closing the list on a further level sends nothing, and it opens on the first one again': async function () {
    await choose(list('sub'), 'Role'); await next(list('sub'), 'Defender'); await leave(list('sub')); same([isOpen(el('sub')), names(el('sub')), at(), sent('/dropdown/close'), sent('/dropdown/select').length, sent('/dialog closed').length], [false, ['Rest'], 'sub', ['/dropdown/close?id=sub'], 0, 0], 'open, entries, focus, closed in the game, sent, dialog closed');
    await choose(list('sub'), 'Role', true); await next(list('sub'), 'Defender'); await pick(list('sub'), 'Defender'); await wait(); same(sent('/dropdown/select'), ['/dropdown/select?path=1&index=0&id=sub'], 'sent the second time');
  },
  'closing the list while the next entries load': async function () {
    await open(list('sub')); await until(function () { return names(el('sub')).length === 2; }, 'entries'); await wait(30); SLOW = 1200; TOLD = []; await pick(list('sub'), 'Role'); SLOW = 15; await leave(list('sub')); await wait();
    same([isOpen(el('sub')), names(el('sub')), at(), sent('/dropdown/close').length, TOLD], [false, ['Rest'], 'sub', 1, []], 'open, entries, focus, closed in the game, said');
    await choose(list('sub'), 'Role', true); await next(list('sub'), 'Defender'); same(isOpen(el('sub')), true, 'open the next time');
  },
  'opened again right after a pick on a further level, it starts on the first one': async function () {
    await choose(list('sub'), 'Role'); await next(list('sub'), 'Defender'); SLOW = 600; await pick(list('sub'), 'Defender'); await until(function () { return sent('/dropdown/select').length; }, 'pick sent'); await open(list('sub'), true); SLOW = 15; await next(list('sub'), 'Rest'); await wait();
    same([isOpen(el('sub')), names(el('sub')), at()], [true, ['Rest', 'Role, submenu'], 'entry Role, submenu'], 'open, entries, focus');
  },
  'a press that comes to nothing is not taken for a pick later': async function () {
    await start({ mark: 0, shut: ['', ' disabled'] }); await choose(list('sub'), 'Role'); await next(list('sub'), 'Defender');
    if (WAY === 'key') { press(el('sub').options[0], 'Enter'); } else { await real('entry', 'Midfielder'); }   // Safari acts on neither: one is no real key, the other not allowed
    await wait(); same([isOpen(el('sub')), at()], [true, 'entry Defender'], 'open, focus'); await leave(list('sub')); await wait(); same([sent('/dropdown/select').length, sent('/dropdown/close').length], [0, 1], 'sent, closed in the game');
  },
  'a list on a player card that was left on a further level starts on its first one again': async function () {
    var get = function () { return document.querySelector('#card-panel select'); }, all = ['Bench', 'Reserves', 'Youth, submenu']; fmplayer('card'); await wait(); await choose(get, 'Youth'); await next(get, 'Under 19'); el('other').focus(); await wait(); same([isOpen(get()), at()], [false, 'other'], 'open, focus');
    await open(get); await wait(); same([isOpen(get()), names(get()), at()], [true, all, 'entry Bench'], 'opened again: open, entries, focus'); await pick(get, 'Youth'); await next(get, 'Under 19'); await pick(get, 'Under 18'); await wait(); same(sent('/dropdown/select'), ['/dropdown/select?path=2.2&index=1&id=card'], 'sent');
  },
  'the page says so when the next entries take long': async function () { await open(list('sub')); await until(function () { return names(el('sub')).length === 2; }, 'entries'); await wait(30); SLOW = 1200; TOLD = []; await pick(list('sub'), 'Role'); await next(list('sub'), 'Defender'); same(TOLD, [['Loading', 'none']], 'said'); }
});
tests(['key'], true, {
  'Right goes in and Left goes back to the entry one came from': async function () {
    await open(list('place')); await until(function () { return names(el('place')).length === 220; }, 'entries'); await wait(30); for (var k of ['ArrowLeft', 'ArrowLeft']) { await real('key', k); } await wait(); same([names(el('place')).length, at(), asked().length], [220, 'entry Saudi Arabia, submenu', 1], 'Left on the first level: entries, focus, asked');
    await real('key', 'ArrowRight'); await next(list('place'), 'A, submenu'); same(at(), 'entry R, submenu', 'in'); await real('key', 'ArrowDown'); await real('key', 'ArrowRight'); await next(list('place'), 'Makkah'); await real('key', 'ArrowRight'); await wait(); same([isOpen(el('place')), at()], [true, 'entry Makkah'], 'Right on an entry that leads nowhere: open, focus');
    await real('key', 'ArrowLeft'); await next(list('place'), 'A, submenu'); same([names(el('place')).length, at()], [10, 'entry T, submenu'], 'back: entries, focus'); await real('key', 'ArrowLeft'); await next(list('place'), 'Country 0, submenu'); same([names(el('place')).length, at(), isOpen(el('place'))], [220, 'entry Saudi Arabia, submenu', true], 'back again: entries, focus, open');
    same(sent('/dropdown/collapse'), ['/dropdown/collapse?path=172&id=place', '/dropdown/collapse?path=&id=place'], 'told the game');
    await real('key', 'Enter'); await next(list('place'), 'A, submenu'); await pick(list('place'), 'M,'); await next(list('place'), 'Makkah'); await pick(list('place'), 'Medina'); await wait(); same(sent('/dropdown/select'), ['/dropdown/select?path=172.6&index=1&id=place'], 'sent');
  },
  'a key held down picks nothing and goes in no further': async function () {
    await open(list('place')); await until(function () { return names(el('place')).length === 220; }, 'entries'); await wait(30); await real('key', 'Enter'); for (var n = 0; n < 12; n++) { await real('key', 'Held+Enter'); await real('key', 'Held+Space'); } await wait();
    same([isOpen(el('place')), names(el('place')).length, sent('/dropdown/expand').length], [true, 10, 1], 'open, entries, times asked'); await pick(list('place'), 'M,'); await next(list('place'), 'Makkah'); for (n = 0; n < 5; n++) { await real('key', 'Held+Enter'); } await wait(); same([isOpen(el('place')), sent('/dropdown/select').length], [true, 0], 'on the last level: open, sent');
  },
  'Left and Right do nothing in a list without further levels': async function () { for (var [id, on] of [['db', 'Medium database'], ['ti', 'Mixed, vary it'], ['tir', 'Mixed, vary it']]) { await start({ db: 1, ti: 1, tir: 1 }); await open(list(id)); await until(function () { return names(el(id)).length > 2; }, 'entries'); await wait(30); for (var k of ['ArrowRight', 'ArrowLeft', 'ArrowLeft']) { await real('key', k); same([isOpen(el(id)), at()], [true, 'entry ' + on], id + ' after ' + k); } await leave(list(id)); } },
  'Space goes in too, and so does a click': async function () {
    await open(list('sub')); await until(function () { return names(el('sub')).length === 2; }, 'entries'); await wait(30); await real('key', 'ArrowDown'); await real('key', 'Space'); await next(list('sub'), 'Defender'); same(isOpen(el('sub')), true, 'open after Space'); await leave(list('sub'));
    await open(list('sub')); await until(function () { return names(el('sub')).length === 2; }, 'entries'); await wait(30); await real('click', '#sub option:nth-child(2)'); await next(list('sub'), 'Defender'); same(isOpen(el('sub')), true, 'open after a click'); await real('click', '#sub option:nth-child(2)'); await wait(); same(sent('/dropdown/select'), ['/dropdown/select?path=1&index=1&id=sub'], 'sent');
  },
  'moving on from a further level closes the list': async function () {
    await choose(list('sub'), 'Role'); await next(list('sub'), 'Defender'); await real('key', 'Tab'); await wait(); same([isOpen(el('sub')), names(el('sub')), at(), sent('/dropdown/close').length, sent('/dropdown/select').length], [false, ['Rest'], 'place', 1, 0], 'Tab to the next list: open, entries, focus, closed in the game, sent');
    await choose(list('sub'), 'Role'); await next(list('sub'), 'Defender'); el('other').focus(); await wait(); same([isOpen(el('sub')), names(el('sub')), at(), sent('/dropdown/close').length], [false, ['Rest'], 'other', 2], 'elsewhere: open, entries, focus, closed in the game');
  }
});
tests(['voiceover'], true, {
  'a press that Safari hides from the page closes the list, and the next one opens it on the next entries': async function () {
    for (var [id, entry, first, picked, answer] of [['sub', 'Role', 'Defender', 'Midfielder', '/dropdown/select?path=1&index=1&id=sub'], ['long', 'Load more', 'Albania', 'Chile', '/dropdown/select?path=&index=2&id=long']]) {
      LOG = []; await open(list(id)); await until(function () { return names(el(id)).length > 1; }, 'entries'); await wait(30); Array.from(el(id).options).forEach(function (o) { o.textContent = o.textContent; });
      await pick(list(id), entry); await wait(); same([isOpen(el(id)), at(), sent('/dropdown/close').length], [false, id, 0], id + ': open, focus, closed in the game'); await open(list(id), true); await wait(); same([isOpen(el(id)), names(el(id))[0], at().slice(0, 5)], [true, first, 'entry'], id + ' opened again: open, first entry, focus');
      await pick(list(id), picked); await wait(); same(sent('/dropdown/select'), [answer], id + ': sent');
    }
  }
});
// --- opening, closing and where VoiceOver ends up ---
tests(['key', 'voiceover'], true, {
  'one press opens the list with everything in it, on the current entry': async function () {
    await start({ db: 1 }); await open(list('db')); await until(function () { return names(el('db')).length === 4; }, 'entries'); await wait(30);
    same([isOpen(el('db')), names(el('db')), at(), shown(el('db')), sent('/dropdown/open').length], [true, SIZES, 'entry Medium database', 'Medium database', 1], 'open, entries, focus, ticked, times loaded');
  },
  'a menu with nothing chosen starts on its first entry and shows its own name again afterwards': async function () {
    await open(list('menu')); await until(function () { return names(el('menu')).length === 2; }, 'entries'); await wait(30); same([at(), shown(el('menu'))], ['entry Set all', ''], 'focus, ticked');
    await pick(list('menu'), 'Clear'); await wait(); same([sent('/dropdown/select'), names(el('menu')), shown(el('menu'))], [['/dropdown/select?path=&index=1&id=menu'], ['More'], 'More'], 'sent, entries, shown');
  },
  'entries the game does not allow are passed over, also when there are no others': async function () {
    await open(list('some')); await wait(); same([names(el('some')), at()], [['Sell', 'Loan'], 'entry Loan'], 'entries, focus'); await leave(list('some'));
    await open(list('none')); await wait(); same([isOpen(el('none')), names(el('none')), at()], [true, ['Sell', 'Loan'], 'none'], 'none allowed: open, entries, focus'); await leave(list('none')); await wait();
    same([isOpen(el('none')), names(el('none')), sent('/dropdown/select').length, sent('/dialog closed').length], [false, ['Staff actions'], 0, 0], 'none allowed: open afterwards, entries, sent, dialog closed');
  },
  'the entry that is current already changes nothing': async function () { await choose(list('db'), 'Small'); await wait(); same([sent('/dropdown/select').length, sent('/dropdown/close').length, isOpen(el('db')), names(el('db')), document.activeElement.id], [0, 1, false, ['Small database'], 'db'], 'sent, closed in the game, open, entries, focus'); },
  'VoiceOver is never sent away while a list fills': async function () {
    var was = [], focus = HTMLElement.prototype.focus; HTMLElement.prototype.focus = function () { if (this.tagName === 'OPTION') { was.push(focusNow.call(document).tagName); } return focus.apply(this, arguments); };
    for (var id of ['db', 'ti', 'tir']) { was = []; await open(list(id)); await until(function () { return names(el(id)).length > 2; }, 'entries'); await wait(30); same(was.indexOf('BODY') < 0 && was.length > 0, true, id + ' (focus was on ' + was + ')'); await leave(list(id)); }
  },
  'VoiceOver stays on the list after a pick': async function () {
    var seen = [], timer; function follow() { seen = []; clearInterval(timer); timer = setInterval(function () { if (seen[seen.length - 1] !== at()) { seen.push(at()); } }, 2); }
    for (var id of ['db', 'ti', 'tir']) { await open(list(id)); await until(function () { return names(el(id)).length > 2; }, 'entries'); await wait(30); follow(); await pick(list(id), { db: 'Large', ti: 'Mixed', tir: 'Long' }[id]); await wait(); same([at(), seen.indexOf('BODY')], [id, -1], id + ' (focus was on ' + seen + ')'); }
    LOG = []; await choose(list('cell'), 'Bench 1'); await wait(); same([at(), names(el('cell'))], ['cell', ['Bench 1']], 'in a table: focus, entries'); await until(function () { return sent('/body').length > 1; }, 'the second page update'); await wait(); same(at(), 'cell', 'in a table: focus after the second page update');
  },
  'opened again before the page has caught up with a pick': async function () {
    async function again(id, first, now, then) {
      LOG = []; await choose(list(id), first); await until(function () { return sent('/body').length; }, 'page update'); await open(list(id), true); await wait(); same([isOpen(el(id)), names(el(id)).length > 2, at()], [true, true, 'entry ' + now], id + ': open, all entries, focus');
      await pick(list(id), then); await wait();
    }
    SLOW = 60; await again('db', 'Large', 'Large database', 'Small'); same([sent('/dropdown/select').length, el('count').textContent], [2, '15000 players'], 'sizes sent, page');
    LOG = []; await choose(list('one'), 'Send'); await until(function () { return sent('/body').length; }, 'page update'); await open(list('one'), true); await wait(); same([isOpen(el('one')), at(), sent('/dropdown/open').length], [true, 'entry Send', 2], 'one entry: open, focus, times loaded'); await pick(list('one'), 'Send'); await wait(); same(sent('/dropdown/select').length, 2, 'one entry: times sent');
    await again('ti', 'Mixed', 'Mixed, vary it', 'Short'); same([sent('/teaminstructions/set').length, GAME.ti], [2, 0], 'instructions sent, game');
  },
  'closed and opened again while it still loads': async function () {
    for (var id of ['db', 'tir']) {
      SLOW = 1200; LOG = []; await open(list(id)); await wait(20); await (WAY === 'key' ? real('key', 'Escape') : real('press', el(id).getAttribute('aria-label'))); same(isOpen(el(id)), false, id + ': open after closing'); await open(list(id), true); await wait();
      same([isOpen(el(id)), names(el(id)).length > 2, at().slice(0, 5), sent('/dropdown/open').length + sent('/teaminstructions/remotestate').length], [true, true, 'entry', 1], id + ': open, all entries, focus, times loaded'); SLOW = 15; await leave(list(id));
    }
  },
  'opened again while a pick is still being sent': async function () {
    SLOW = 600; await choose(list('db'), 'Large'); await until(function () { return sent('/dropdown/select').length; }, 'pick sent'); await open(list('db'), true); await wait();
    same([isOpen(el('db')), names(el('db')), at()], [true, SIZES, 'entry Large database'], 'open, entries, focus'); await pick(list('db'), 'Medium'); await wait(); same(el('count').textContent, '30000 players', 'page');
  },
  'an open list can be closed from its own button': async function () {
    for (var refused of [false, true]) {
      REFUSE = refused; LOG = []; await open(list('db')); await wait(); el('db').focus(); await wait(); same([isOpen(el('db')), at()], [true, 'db'], 'open, focus'); await leave(list('db')); await wait();
      same([isOpen(el('db')), names(el('db')), at(), sent('/dialog closed').length, sent('/dropdown/close').length], [false, ['Small database'], 'db', 0, refused ? 0 : 1], (refused ? 'refused' : 'filled') + ': open, entries, focus, dialog closed, closed in the game');
    }
    REFUSE = false; await choose(list('db'), 'Large', true); await wait(); same(el('count').textContent, '60000 players', 'page afterwards');
  },
  'from one open list straight to another': async function () {
    await open(list('db')); await until(function () { return names(el('db')).length === 4; }, 'entries'); await wait(30);
    if (WAY === 'key') { await leave(list('db')); } await choose(list('menu'), 'Clear', true); await wait();
    same([sent('/dropdown/select'), isOpen(el('db')), names(el('db'))], [['/dropdown/select?path=&index=1&id=menu'], false, ['Small database']], 'sent, first list open, its entries');
  }
});
tests(['key'], true, {
  'arrows, Home, End and Return leave a closed list alone': async function () {
    for (var id of ['db', 'ti', 'tir', 'move', 'menu']) { var s = el(id), text = names(s); s.focus(); for (var k of ['ArrowDown', 'ArrowUp', 'Home', 'End', 'Enter']) { await real('key', k); await wait(20); same([el(id) === s, isOpen(s), names(s), s.selectedIndex, at()], [true, false, text, 0, id], id + ' after ' + k + ': same list, open, entries, index, focus'); } }
    await wait(); same(LOG.filter(function (u) { return u.indexOf('/speak') !== 0; }), [], 'asked of the game');
  },
  'a typed letter picks nothing on a closed list and finds an entry in an open one': async function () {
    el('move').focus(); await real('key', 'KeyF'); same([shown(el('move')), isOpen(el('move'))], ['Near post', false], 'closed list');
    await open(list('db')); await until(function () { return names(el('db')).length === 4; }, 'entries'); await wait(30); await real('key', 'KeyL'); same(at(), 'entry Large database', 'open list'); await real('key', 'Space'); await wait(); same(el('count').textContent, '60000 players', 'page after Space');
  },
  'Escape closes the list and nothing else': async function () {
    for (var id of ['db', 'ti', 'tir', 'move']) { var text = shown(el(id)); await open(list(id)); await wait(); same(isOpen(el(id)), true, id + ' opens'); await real('key', 'ArrowDown'); await real('key', 'Escape'); await wait(); same([isOpen(el(id)), shown(el(id)), at()], [false, text, id], id + ': open, shown, focus'); }
    same([sent('/dialog closed').length, sent('/dropdown/select').length, sent('/dropdown/close').length, sent('/teaminstructions/set').length, sent('/activate').length], [0, 0, 1, 0, 0], 'dialog closed, sent, closed in the game, instructions, moves');
  },
  'Escape while the list still loads': async function () {
    SLOW = 1200; await open(list('db')); await wait(40); await real('key', 'Escape'); await wait(); same([sent('/dropdown/open').length, sent('/dropdown/close').length, sent('/dialog closed').length, isOpen(el('db')), names(el('db')), at()], [1, 1, 0, false, ['Small database'], 'db'], 'loaded, closed in the game, dialog closed, open, entries, focus');
    SLOW = 15; await choose(list('db'), 'Large'); await wait(); same(el('count').textContent, '60000 players', 'page afterwards');
  },
  'Return while the list still loads picks nothing': async function () { SLOW = 1200; await open(list('db')); await wait(40); await real('key', 'Enter'); await wait(); same([sent('/dropdown/select').length, isOpen(el('db')), names(el('db'))], [0, false, ['Small database']], 'sent, open, entries'); },
  'a list the game refuses can be closed again': async function () { REFUSE = true; await open(list('db')); await wait(); await real('key', 'Escape'); await wait(); same([sent('/dialog closed').length, isOpen(el('db')), names(el('db')), at()], [0, false, ['Small database'], 'db'], 'dialog closed, open, entries, focus'); },
  'keys on the button of an open list lead back into it': async function () {
    await start({ db: 1 }); await open(list('db')); await until(function () { return names(el('db')).length === 4; }, 'entries'); await wait(30);
    for (var k of ['ArrowDown', 'ArrowUp', 'Space', 'Enter', 'KeyL']) { el('db').focus(); await real('key', k); same([isOpen(el('db')), at(), shown(el('db'))], [true, 'entry Medium database', 'Medium database'], k + ': open, focus, ticked'); }
    await real('key', 'ArrowDown'); await real('key', 'Enter'); await wait(); same(el('count').textContent, '60000 players', 'page');
  },
  'moving on closes an open list': async function () {
    for (var id of ['db', 'ti', 'move']) { var text = shown(el(id)); await open(list(id)); await wait(); el('other').focus(); await wait(); same([isOpen(el(id)), shown(el(id)), at()], [false, text, 'other'], id + ': open, shown, focus'); }
    same([sent('/dropdown/select').length, sent('/dropdown/close').length], [0, 1], 'sent, closed in the game');
    await open(list('db')); await wait(); await real('key', 'Tab'); await wait(); same([isOpen(el('db')), names(el('db')), at(), sent('/dropdown/close').length], [false, ['Small database'], 'menu', 2], 'after Tab to the next list: open, entries, focus, closed in the game');
  },
  'moving on while the list still loads': async function () { SLOW = 1200; await open(list('db')); await wait(40); el('other').focus(); await wait(); same([isOpen(el('db')), names(el('db')), at(), sent('/dropdown/close').length], [false, ['Small database'], 'other', 1], 'open, entries, focus, closed in the game'); },
  'a page update waits for an open list': async function () {
    await open(list('db')); await until(function () { return names(el('db')).length === 4; }, 'entries'); await wait(30); var s = el('db'); FM.core.refresh(); await wait(); same([el('db') === s, isOpen(s), names(s), at(), sent('/body').length], [true, true, SIZES, 'entry Small database', 0], 'same list, open, entries, focus, updates');
    await real('key', 'Escape'); await wait(); same(sent('/body').length, 1, 'updates afterwards');
  },
  'page updates leave a closed list as it is': async function () { var s = el('db'); s.focus(); FM.core.refresh(); await wait(); FM.core.refresh(); await wait(); same([el('db') === s, names(s), at(), names(el('off'))], [true, ['Small database'], 'db', ['Euro']], 'same list, entries, focus, locked list'); },
  'a click opens the list and picks an entry too': async function () {
    await real('click', '#db'); await wait(); await real('click', '#db option:nth-child(3)'); await wait(); same(el('count').textContent, '60000 players', 'page after a click on an entry'); await start({ db: 0 });
    await real('click', '#db'); await until(function () { return names(el('db')).length === 4; }, 'entries'); await wait(30); same([isOpen(el('db')), at(), sent('/dropdown/open').length], [true, 'entry Small database', 1], 'open, focus, times loaded'); await leave(list('db'));
    await real('click', '#ti'); await wait(); same([isOpen(el('ti')), names(el('ti')).length, at()], [true, 3, 'entry Short, keep it close'], 'instruction: open, entries, focus'); await leave(list('ti'));
    await real('click', '#tir'); await wait(); same([isOpen(el('tir')), names(el('tir')).length, at()], [true, 3, 'entry Mixed, vary it'], 'instruction read from the game: open, entries, focus');
  }
});
// --- what VoiceOver says on a closed list ---
function read(name) { return real('read', name); }
tests(['voiceover'], true, {
  'the amount after "increase" and "decrease"': async function () {
    await read('Wage'); await start({ pay: 2400 }); same(await read('Wage'), '\u00a32,400 p/w', 'at first');
    for (var step of [['pay_up', '\u00a32,500 p/w'], ['pay_up', '\u00a32,600 p/w'], ['pay_dn', '\u00a32,500 p/w']]) { el(step[0]).focus(); el(step[0]).click(); await wait(); same([await read('Wage'), names(el('pay')), at()], [step[1], [step[1]], step[0]], 'after ' + step[0] + ': VoiceOver, page, focus'); }
    await choose(list('pay'), 'Send'); await wait(); same(sent('/dropdown/select'), ['/dropdown/select?path=&index=0&id=pay'], 'the list still works');
  },
  'a list that has the focus while the game changes it': async function () {
    await read('Wage'); await start({ pay: 2400 }); el('pay').focus(); await read('Wage'); var s = el('pay');
    for (var pay of [2500, 2600]) { GAME.pay = pay; FM.core.refresh(); await wait(); same([await read('Wage'), at(), el('pay') === s], [wage(), 'pay', true], 'VoiceOver, focus, same list'); }
  },
  'a locked list': async function () { await read('Currency'); await start({ money: 'Euro' }); await read('Currency'); GAME.money = 'Pound'; FM.core.refresh(); await wait(); same(await read('Currency'), 'Pound', 'VoiceOver'); },
  'a menu after its first entry was picked': async function () { await read('More'); await start({}); await read('More'); await choose(list('menu'), 'Set all'); await wait(); same([await read('More'), at()], ['More', 'menu'], 'VoiceOver, focus'); },
  'an instruction after its list was opened and closed': async function () { await read('Passing'); await start({}); await read('Passing'); await open(list('ti')); await wait(); await leave(list('ti')); same([await read('Passing'), at()], ['Short', 'ti'], 'VoiceOver, focus'); }
});
// --- the page as Windows gets it ---
tests(['key'], false, {
  'Windows: Space loads the entries, Return sends the one shown': async function () { el('db').focus(); same(press(el('db'), 'Space'), false, 'opens at once'); await wait(); same([names(el('db')), shown(el('db')), press(el('db'), 'Space')], [SIZES, 'Small database', true], 'entries, shown, opens'); el('db').selectedIndex = 2; await wait(); same(sent('/dropdown/select').length, 0, 'before Return'); press(el('db'), 'Enter'); await wait(); same(sent('/dropdown/select').length, 1, 'after Return'); },
  'Windows: Down loads a list and moves one entry on': async function () { el('db').focus(); press(el('db'), 'ArrowDown'); await wait(); same([sent('/dropdown/open').length, shown(el('db')), names(el('db'))], [1, 'Medium database', SIZES], 'loaded, shown, entries'); },
  'Windows: Escape and moving on send nothing': async function () { el('db').focus(); press(el('db'), 'Space'); await wait(); press(el('db'), 'Escape'); await wait(); press(el('db'), 'Space'); await wait(); el('other').focus(); await wait(); same([sent('/dropdown/select').length, sent('/dropdown/close').length, shown(el('db')), at()], [0, 2, 'Small database', 'other'], 'sent, closed, shown, focus'); }
});
