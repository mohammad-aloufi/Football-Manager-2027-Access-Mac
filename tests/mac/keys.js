// Commands on a Mac: which keys give them, what they answer and how the page names them. game.js explains how these run.

tests(['key'], true, {
  'Option gives the commands that Command cannot give or that 1Password takes, and Control opens bookmarks': async function () {
    var keys = {
      'Option+KeyM': '/matchchord?digit=m&taps=1', 'Option+KeyC': '/nav?target=calendar', 'Option+KeyH': '/holiday', 'Option+Backquote': '/matchchord?digit=tick&taps=1', 'Option+Backslash': '/continue',
      'Control+Digit1': '/bookmark?slot=1', 'Control+Digit0': '/bookmark?slot=10', 'Control+Minus': '/bookmark?slot=11', 'Control+Equal': '/bookmark?slot=12' };
    await start(); for (var on of ['p1', 'db', 'fixed']) { for (var k in keys) { el(on).focus(); LOG = []; await real('key', k); await until(function () { return asked().length; }, k + ' on ' + on); await wait(60); same(asked(), [keys[k]], k + ' on ' + on); } }
    same([el('fixed').value, isOpen(el('db'))], ['one two three', false], 'field that takes no text, list open');
  },
  'the other commands have one key: with Command they have nothing on Option': async function () {
    await start();
    for (var on of ['p1', 'db', 'fixed', 'go']) { for (var k of ['Digit1', 'Digit2', 'Digit3', 'Digit4', 'Digit5', 'Digit6', 'Digit7', 'KeyI', 'KeyP', 'KeyS', 'BracketLeft', 'BracketRight', 'Enter']) { for (var held of ['Option+', 'Option+Shift+']) {
      el(on).focus(); LOG = []; await real('key', held + k); await wait(20); same([asked(), document.activeElement.id, isOpen(el('db'))], [[], on, false], held + k + ' on ' + on + ': asked of the game, focus, list open'); } } }
  },
  'Command gives the same commands except C, H and M, and macOS does nothing with them': async function () {
    var keys = {
      'Command+Digit1': '/matchchord?digit=1&taps=1', 'Command+Digit4': '/matchchord?digit=4&taps=1', 'Command+Digit7': '/matchchord?digit=7&taps=1',
      'Command+KeyI': '/describe?id=p1', 'Command+KeyP': '/matchchord?digit=p&taps=1', 'Command+KeyS': '/save', 'Command+BracketLeft': '/history?dir=back', 'Command+BracketRight': '/history?dir=forward',
      'Command+Enter': '/continue/press', 'Command+Backslash': '/continue' };
    await start(); var left = []; window.addEventListener('keydown', function (e) { if (!e.defaultPrevented) { left.push(e.code); } });
    for (var on of ['p1', 'db', 'name']) { for (var k in keys) { el(on).focus(); LOG = []; await real('key', k); await until(function () { return asked().length; }, k + ' on ' + on); await wait(60); same([asked(), left], [[keys[k].replace('p1', on)], []], k + ' on ' + on + ': asked of the game, left to Safari'); } }
    same([el('name').value, isOpen(el('db'))], ['one two three', false], 'text field, list open');
  },
  'forward right after back waits for the page that is still on its way, and the other way round': async function () {
    var keys = { back: 'Command+BracketLeft', forward: 'Command+BracketRight' };
    for (var [first, then] of [['back', 'forward'], ['forward', 'back']]) {
      await start({ place: 3, slow: 0 }); el('p1').focus(); TOLD = []; GAME.slow = 500; await real('key', keys[first]); await until(function () { return FM.core.refreshing; }, 'the next page'); await wait(60);
      await real('key', keys[then]); await until(function () { return sent('/history').length > 1; }, then + ' right after ' + first); GAME.slow = 0; await wait(); same([sent('/history'), TOLD], [['/history?dir=' + first, '/history?dir=' + then], []], 'asked of the game, said');
    }
  },
  'a command that is held down is given once': async function () {
    var keys = { 'Command+Enter': '/continue/press', 'Command+KeyS': '/save', 'Command+BracketLeft': '/history', 'Command+BracketRight': '/history', 'Option+KeyC': '/nav', 'Option+KeyH': '/holiday', 'Control+Digit1': '/bookmark' };
    for (var on of ['p1', 'db']) { for (var k in keys) { SLOW = 15; await start(); el(on).focus(); LOG = []; SLOW = 40; await real('key', k); for (var n = 0; n < 6; n++) { await real('key', 'Held+' + k); await wait(20); } await wait(); same(sent(keys[k]).length, 1, k + ' on ' + on); } }
  },
  'a command that is held down does not undo what its first press started': async function () {
    await start({ place: 3 }); el('p1').focus(); GAME.slow = 400; await real('key', 'Command+Enter'); GAME.place = 4; send('/events', 'screen', 'screen4'); send('/events', 'simarrive', 'screen4\tother');
    for (var n = 0; n < 5; n++) { await real('key', 'Held+Command+Enter'); } await wait(); same([at(), sent('/continue/press').length], ['other', 1], 'focus on the new page, times pressed');
  },
  'Command keys that mean something on every Mac are left alone': async function () {
    for (var on of ['p1', 'db', 'name']) { el(on).focus();
      for (var k of ['KeyC', 'KeyV', 'KeyX', 'KeyA', 'KeyZ', 'KeyF', 'KeyH', 'KeyM', 'KeyQ', 'KeyR', 'KeyW', 'Digit8', 'Digit9', 'Digit0', 'Minus', 'ArrowLeft', 'ArrowRight']) { same([press(el(on), k, { metaKey: true }), asked()], [true, []], 'Command+' + k + ' on ' + on); }
      for (k of ['KeyC', 'KeyH', 'KeyM', 'KeyZ', 'BracketLeft', 'BracketRight', 'Digit3', 'Digit4']) { same([press(el(on), k, { metaKey: true, shiftKey: true }), asked()], [true, []], 'Command+Shift+' + k + ' on ' + on); } }
  },
  'VoiceOver gives the answers, and the answer to a command cuts in': async function () {
    el('p1').focus(); await real('key', 'Command+KeyI'); await wait(); await real('key', 'Command+KeyI'); await wait(); await real('key', 'Command+KeyS'); await wait(); await real('key', 'Command+Backslash'); await wait();
    same(TOLD, [['Striker, 27 years old', 'all'], ['Striker, 27 years old', 'all'], ['Saving', 'all'], ['Continue, Monday 09:00', 'all']], 'answers');
  },
  'every number gives its command, and a second press soon after asks for more': async function () {
    for (var n = 1; n < 8; n++) { el('p1').focus(); LOG = []; await real('key', 'Command+Digit' + n); await until(function () { return asked().length; }, 'Command and ' + n); same(asked(), ['/matchchord?digit=' + n + '&taps=1'], 'Command and ' + n); }
    for (n = 1; n < 10; n++) { LOG = []; await real('key', 'Control+Digit' + n); await until(function () { return asked().length; }, 'Control and ' + n); same(asked(), ['/bookmark?slot=' + n], 'Control and ' + n); }
    for (var [key, digit] of [['Option+Backquote', 'tick'], ['Command+Digit1', '1'], ['Command+Digit4', '4']]) { await wait(500); LOG = []; await real('key', key); await real('key', key); await until(function () { return asked().length > 1; }, 'both presses of ' + key); same(asked(), [1, 2].map(function (t) { return '/matchchord?digit=' + digit + '&taps=' + t; }), key + ' twice'); }
  },
  'Escape closes the actions of an item, and a dialog': async function () {
    await start({ menus: true }); el('p2').focus(); await real('key', 'Control+Enter'); await until(function () { return el('squad'); }, 'the actions'); await real('key', 'Escape'); await until(function () { return el('p2'); }, 'the page again'); await wait(); same([!!el('squad'), at(), sent('/dialog closed').length], [false, 'p2', 0], 'actions');
    el('other').focus(); await real('key', 'Escape'); await wait(); same(sent('/dialog closed').length, 1, 'dialog');
  },
  'in Messages Option and the arrows move between the list and the text': async function () {
    await start(); el('go').insertAdjacentHTML('afterend', '<div id="inbox" data-fm-msg-list tabindex="-1"><button id="mail">Welcome</button></div><div id="text" data-fm-msg-body tabindex="-1">Hello</div>');
    for (var [from, key, to] of [['p1', 'Right', 'text'], ['text', 'Left', 'inbox'], ['mail', 'Right', 'text'], ['db', 'Left', 'inbox']]) { el(from).focus(); LOG = []; await real('key', 'Option+Arrow' + key); await wait(60); same([document.activeElement.id, asked(), isOpen(el('db'))], [to, [], false], key + ' from ' + from); }
  },
  'in a text field Option types special letters, and the commands have Command': async function () {
    await start();
    for (var type of ['text', 'password', 'search']) {
      var n = el('name'); n.type = type; n.value = ''; n.focus(); LOG = [];
      for (var k of ['KeyC', 'Shift+KeyC', 'KeyS', 'KeyI', 'KeyP', 'KeyH', 'KeyM', 'Digit1', 'Digit7', 'Backquote', 'BracketLeft', 'BracketRight', 'Backslash']) { await real('key', 'Option+' + k); }
      await wait(60); same([n.value, asked()], ['çÇßˆπ¡¡¡¡¡¡¡¡', []], type + ': typed, asked of the game');
      await real('key', 'Command+KeyS'); await until(function () { return asked().length; }, 'the command'); same([n.value.length, asked()], [13, ['/save']], type + ': with Command');
    }
  },
  'in a text field Option and the arrows move by word': async function () {
    var n = el('name'); n.focus(); n.setSelectionRange(13, 13); await real('key', 'Option+ArrowLeft'); same([n.selectionStart, n.selectionEnd], [8, 8], 'one word left');
    await real('key', 'Option+Shift+ArrowLeft'); same([n.selectionStart, n.selectionEnd], [4, 8], 'selected');
    n.setSelectionRange(0, 0); await real('key', 'Option+ArrowRight'); same([n.selectionStart, n.selectionEnd], [3, 3], 'one word right'); same(asked(), [], 'asked of the game');
  },
  'Control+Return opens the actions of the item with the focus': async function () {
    el('p2').focus(); await real('key', 'Control+Enter'); await wait(); same(asked(), ['/contextmenu?id=p2&screen=screen1'], 'asked of the game');
    LOG = []; el('other').focus(); same([press(el('other'), 'Enter', { ctrlKey: true }), asked()], [true, []], 'an item without actions: left to Safari, asked of the game');
  },
  'the page still names Mac keys when the game changes a text by itself': async function () {
    await start(); function named() { return ['p1', 'mark', 'other'].map(function (id) { return el(id).textContent; }); }
    var node = el('p1').firstChild; send('/events', 'values', JSON.stringify({ p1: 'Player A, Alt I for more info', mark: 'Portal, Ctrl 1', other: 'Next 2' })); same(named(), ['Player A, Command I for more info', 'Portal, Control 1', 'Next 2'], 'the same names again, a new text');
    send('/events', 'values', JSON.stringify({ p1: 'Player C, Alt I for more info', mark: 'Squad, Ctrl minus' })); same(named(), ['Player C, Command I for more info', 'Squad, Control minus', 'Next 2'], 'new names'); same(el('p1').firstChild === node, true, 'VoiceOver keeps its place');
  },
  'the page names Mac keys, also after an update and in answers': async function () {
    function named() { return [el('p1').textContent, el('mark').textContent, el('pitch').getAttribute('aria-label')]; }
    var mac = ['Player A, Command I for more info', 'Portal, Control 1', 'Formation. Arrow keys move between players; Return for options.'];
    same(named(), mac, 'at first'); var changes = 0; new MutationObserver(function (m) { changes += m.length; }).observe(el('p1'), { characterData: true, childList: true, subtree: true });
    FM.core.refresh(true); await wait(); same([named(), changes, sent('/body').length], [mac, 0, 1], 'after an update: names, changes VoiceOver could notice, updates');
    el('mark').focus(); await real('key', 'Command+KeyI'); await wait(); FM.core.say('Choose a new position. Arrow keys to move, Enter to place, Escape to cancel.');
    same(TOLD.map(function (t) { return t[0]; }), ["Separate from the companion's Control shortcuts.", 'Choose a new position. Arrow keys to move, Return to place, Escape to cancel.'], 'answers');
  }
});
tests(['key'], true, {
  'what the mod says by itself waits for the new page and its focus': async function () {
    await start(); el('p1').focus(); SLOW = 500; TOLD = []; var landed = 0; document.addEventListener('focusin', function () { landed = Date.now(); });
    send('/said', 'message', 'First Team'); await wait(300); FM.core.focusAfter = null; FM.core.refresh(true); FM.core.onRefresh(function () { el('other').focus(); });
    await until(function () { return landed; }, 'the new page'); same(TOLD, [], 'before the new page'); await until(function () { return TOLD.length; }, 'the title');
    same([TOLD, Date.now() - landed > 150], [[['First Team', 'none']], true], 'after it'); await wait(900); same(TOLD.length, 1, 'times said');
  },
  'without a new page the line comes soon, and it names Mac keys': async function () {
    await start(); el('p1').focus(); await wait(300); TOLD = []; var since = Date.now(); send('/said', 'message', 'Portal added, Ctrl 1'); await until(function () { return TOLD.length; }, 'the line');
    same([TOLD, Date.now() - since < 1100], [[['Portal added, Control 1', 'none']], true], 'said');
  },
  'a newer line takes the place of one that was not said yet, except one that comes on top': async function () {
    await start(); TOLD = []; send('/said', 'message', 'Simulating'); await wait(100); send('/said', 'message', 'Simulation complete'); send('/said', 'then', 'Set for you'); await until(function () { return TOLD.length; }, 'the lines'); await wait(900);
    same(TOLD, [['Simulation complete. Set for you', 'none']], 'said');
  },
  'a title does not wait for a slow page, a report does': async function () {
    await start(); SLOW = 3400; TOLD = []; FM.core.refresh(true); send('/said', 'message', 'First Team'); await wait(2300); same(TOLD, [], 'at first'); await wait(500); same(TOLD, [['First Team', 'none']], 'after 2.8 seconds');
    send('/said', 'message', 'Advanced 16 hours to Sunday 5 July 2026 09:00. Overview. Unread message.'); await wait(300); same([FM.core.refreshing, TOLD.length], [true, 1], 'while the page still loads');
    await until(function () { return TOLD.length > 1; }, 'the report'); same([FM.core.refreshing, TOLD[1][0].slice(0, 17)], [false, 'Advanced 16 hours'], 'after the page');
  },
  'a title that VoiceOver has just read as the heading with the focus is not said again': async function () {
    await start(); el('p1').focus(); await wait(300); TOLD = []; send('/said', 'message', 'Advanced Setup'); await wait(100); document.querySelector('h1').focus(); await wait(1300); same(TOLD, [], 'said');
    send('/said', 'message', 'Advanced Setup'); await until(function () { return TOLD.length; }, 'the title'); same(TOLD, [['Advanced Setup', 'none']], 'opened again, focus still there');
  },
  'what the page wants said is not said again by the mod': async function () {
    await start(); TOLD = []; FM.core.say('3 matches'); await wait(); same([TOLD, sent('/speak')], [[['3 matches', 'none']], []], 'said, passed on to the mod');
  }
});
tests(['key', 'voiceover'], true, {
  'in a list the page leaves the entries to VoiceOver and only says what came of a pick': async function () {
    for (var [id, entry, answer] of [['db', 'Large', 'Large database selected'], ['ti', 'Mixed', 'Mixed selected'], ['tir', 'Long', 'Long selected'], ['move', 'Far post', 'Moved A1 to Far post']]) {
      TOLD = []; await open(list(id)); await until(function () { return names(el(id)).length > 1; }, 'entries'); await wait(); same(TOLD, [], id + ': when it opens');
      // VoiceOver's own keys hold Control and Option down. That is no command.
      press(document.activeElement, 'ControlLeft', { key: 'Control', ctrlKey: true }); press(document.activeElement, 'AltLeft', { key: 'Alt', ctrlKey: true, altKey: true });
      await pick(list(id), entry); await until(function () { return TOLD.length; }, 'answer'); await wait(); same(TOLD, [[answer, 'none']], id + ': after a pick');
    }
    SLOW = 1200; TOLD = []; await open(list('menu')); await wait(); same(TOLD, [['Loading', 'none']], 'while a list takes long'); await leave(list('menu'));
  }
});
tests(['key', 'voiceover'], true, {
  'the actions of an item open their submenus in place': async function () {
    async function go(id) { if (WAY === 'voiceover') { await real('entry', el(id).textContent); return; } for (var n = 0; n < 9 && at() !== id; n++) { await real('key', 'ArrowDown'); } same(at(), id, 'arrows went to'); await real('key', 'Enter'); }
    async function shows(id) { await until(function () { return el(id); }, id + ' on the page'); await wait(60); }
    await start({ menus: true }); el('p2').focus(); await FM.contextmenu.open('p2'); await shows('squad'); same(at(), 'done', 'focus at first'); var seen = [], timer = setInterval(function () { if (seen[seen.length - 1] !== at()) { seen.push(at()); } }, 1);
    await go('squad'); await shows('first'); same(at(), 'first', 'focus in the submenu'); await go('up'); await shows('squad'); same(at(), 'squad', 'focus after going back'); await go('squad'); await shows('b'); await go('b'); await until(function () { return el('p2'); }, 'the page'); clearInterval(timer);
    same([sent('/activate').map(function (u) { return u.split('&')[0]; }), seen.indexOf('BODY')], [['/activate?id=squad', '/activate?id=up', '/activate?id=squad', '/activate?id=b'], -1], 'sent, focus on the whole page (it was on ' + seen + ')');
  }
});
tests(['voiceover'], true, {
  "VoiceOver's menu command opens the actions of the item it is on, wherever the focus is": async function () {
    for (var on of ['p1', 'other', 'p2']) { el(on).focus(); LOG = []; await real('menu', 'Player B'); await until(function () { return asked().length; }, 'actions, focus on ' + on); await wait(); same(asked(), ['/contextmenu?id=p2&screen=screen1'], 'focus on ' + on); }
  }
});
tests(['key'], false, {
  'Windows: the page names Alt, Ctrl and Enter, and the mod speaks for itself': async function () {
    same([el('p1').textContent, el('mark').textContent, el('pitch').getAttribute('aria-label')], ['Player A, Alt I for more info', 'Portal, Ctrl 1', 'Formation. Arrow keys move between players; Enter for options.'], 'names');
    el('p1').focus(); press(el('p1'), 'KeyI', { altKey: true }); await wait(); same([sent('/speak'), TOLD], [['/speak?text=Striker%2C%2027%20years%20old'], []], 'spoken by the mod, by the browser');
  }
});
