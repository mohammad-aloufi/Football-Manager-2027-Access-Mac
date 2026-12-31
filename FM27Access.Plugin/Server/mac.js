// What is different on a Mac. WrapShell adds this after app.js there and nowhere else. Tests: tests/mac.

// --- Commands ---
// On a Mac they are given with Command, and app.js knows them with Alt, which is the Mac's Option. Each command has one key. C, H
// and M have Option: Command+C copies, Command+H hides and Command+M minimizes. So do the backtick and the arrows in Messages.
// Only the backslash has both, because 1Password takes Command+backslash.
(function () {
  function named(t) {
    return t.replace(/\bAlt I for more info\b/g, 'Command I for more info').replace(/\bCtrl (?=\d\b|minus\b|equals\b|shortcuts\b)/g, 'Control ')
      .replace(/\bEnter (?=for options\.|places;|to place,)/g, 'Return ');
  }
  // Everything the game sends later passes through here, so VoiceOver never comes across the other names.
  var read = Response.prototype.text;
  Response.prototype.text = function () { return read.call(this).then(named); };
  var write = FM.core.writeLiveText;
  FM.core.writeLiveText = function (on, t) { write(on, named(t)); };
  // What is on the page already does not.
  var page = document.getElementById('fmroot'), texts = document.createTreeWalker(page, NodeFilter.SHOW_TEXT), n;
  while ((n = texts.nextNode())) { if (named(n.data) !== n.data) { n.data = named(n.data); } }
  page.querySelectorAll('[aria-label*="Ctrl"],[aria-label*="Enter"],[aria-label*="Alt"]').forEach(function (n) { n.setAttribute('aria-label', named(n.getAttribute('aria-label'))); });

  // The mod's voice needs Windows. Here VoiceOver says what the page wants said. The answer to a command cuts in, because a
  // second press often asks for something else. The rest waits until VoiceOver has said where the focus went.
  var ask = FM.core.requestText, command = 0;
  function tell(t, how) { if (document.ariaNotify) { document.ariaNotify(named(t), { priority: 'high', interrupt: how }); } }
  document.addEventListener('keydown', function (e) {
    if (/^(Control|Alt|Shift|Meta)/.test(e.code)) { return; }   // VoiceOver's own keys hold some of these down
    command = e.altKey || e.ctrlKey || e.metaKey ? Date.now() : 0;
  }, true);
  FM.core.requestText = function (u) {
    var said = /^\/speak\?text=(.*)/.exec(u);
    if (!said) { return ask.apply(this, arguments); }
    tell(decodeURIComponent(said[1]), Date.now() - command < 3000 ? 'all' : 'none');
    return Promise.resolve('');
  };

  // The mod says some things by itself: the title of a new screen, what happened after Continue, that a bookmark was added.
  // The page often changes along with them, and VoiceOver breaks off when the focus moves. So a line waits until the new page
  // is there and the focus stands still. A title is short and does not wait for a slow page: it has been said before that comes.
  var lines = [], came = 0, moved = 0;
  document.addEventListener('focusin', function () { moved = Date.now(); }, true);
  function due() {
    var now = Date.now(), text = lines.join('. '), on = document.activeElement;
    if (now - came < (text.length < 40 ? 2500 : 10000) && (now - came < 700 || FM.core.refreshing || now - moved < 250)) { setTimeout(due, 50); return; }
    lines = [];
    if (moved < came || on.textContent.trim() !== text) { tell(text, 'none'); }   // else VoiceOver has just read it as a heading
  }
  function line(e) {
    var waiting = lines.length;
    lines = (e.type === 'then' ? lines : []).concat(e.data);
    came = Date.now();
    if (!waiting) { due(); }
  }
  var mod = new EventSource('/said');
  mod.addEventListener('message', line);
  mod.addEventListener('then', line);

  function pressed(e) { return (e.ctrlKey ? 'Control+' : '') + (e.altKey ? 'Option+' : '') + (e.shiftKey ? 'Shift+' : '') + (e.metaKey ? 'Command+' : '') + e.code; }
  // app.js gets the command in place of the key. To app.js any other key means that the player has moved on, so it would drop
  // what the command before is still busy with, like the way back.
  var passing = false;   // a command given with Command, on its way to app.js
  window.addEventListener('keydown', function (e) {
    if (!/^Command\+(Digit[1-7]|KeyI|KeyP|KeyS|BracketLeft|BracketRight|Backslash|Enter)$/.test(pressed(e))) { return; }
    e.preventDefault();
    e.stopImmediatePropagation();
    passing = true;
    e.target.dispatchEvent(new KeyboardEvent('keydown', { key: e.key, code: e.code, altKey: true, repeat: e.repeat, bubbles: true, cancelable: true }));
    passing = false;
  }, true);
  FM.core.keyHandlers.unshift(function (e) {
    var keys = pressed(e);
    // Option gives these and nothing else. In a text field it types ç, ß or @ and moves by word.
    if (!passing && /^Option\+/.test(keys) && (!/^Option\+(Key[CHM]|Backquote|Backslash|ArrowLeft|ArrowRight)$/.test(keys)
        || e.target.matches('textarea,input:not([readonly],[type=checkbox],[type=radio],[type=range])'))) { return true; }
    // Shift+F10 does nothing on a Mac. macOS opens an item's menu with Control+Return, if that is switched on.
    var item = keys === 'Control+Enter' && FM.contextmenu.owner(e);
    if (!item) { return false; }
    e.preventDefault();
    if (!e.repeat) { FM.contextmenu.open(item.id); }
    return true;
  });
})();

// --- Lists ---
// Safari shows a list in a menu of its own: the page does not hear VoiceOver open it, cannot fill it while it is open, and
// never gets the Return that picks an entry. So here lists open inside the page (base-select, from Safari 27 on). An open
// list has the focus on one of its entries, which tells this script when a list opens and closes. app.js only knows lists
// that keep the focus themselves and wait for keys, so it is told just that: the list has the focus, opening it and
// picking are Return, closing it without a pick is Escape.
(function () {
  if (!CSS.supports('appearance', 'base-select')) { FM.core.clog('mac.js: this browser cannot open lists inside the page'); return; }
  document.head.insertAdjacentHTML('beforeend', '<style>select,::picker(select){appearance:base-select}option>span{flex:1;align-self:stretch}</style>');

  function ours(s) { return FM.dropdown.is(s) || FM.ti.is(s) || FM.spmove.is(s); }
  function listOf(n) { var s = n && n.closest && n.closest('select'); return ours(s) ? s : null; }
  // Entries stay on the page for a moment after a pick, but without FM.core.dd the game has closed the list already.
  function filled(s) { return FM.spmove.is(s) || s.hasAttribute('data-loaded') && !!FM.core.dd; }
  // What app.js keeps about a list while it waits for the entries, or for its turn to ask for them.
  function loading(s) { return [FM.dropdown.pending, FM.dropdown.waiting, FM.ti.pending].find(function (p) { return p && (p.el === s || p.id && p.id === s.id); }); }
  // A pick that the game has not answered yet, in any list.
  function underway() { return FM.dropdown.committing || FM.ti.committing || FM.search.committing || FM.date && FM.date.committing; }
  // After an answer that got lost app.js takes nothing from the open list any more, except that it is closed.
  function unsure() { return !!FM.core.dd && FM.dropdown.uncertainOwner === FM.core.dd; }

  var focused = Object.getOwnPropertyDescriptor(Document.prototype, 'activeElement').get;
  Object.defineProperty(document, 'activeElement', { get: function () { var n = focused.call(document); return listOf(n) || n; } });
  // After a pick app.js takes the focus away from the list, which only helps on Windows. VoiceOver would be told that the
  // whole page has it.
  HTMLSelectElement.prototype.blur = function () {};

  var sending = false;
  function send(s, key) {
    sending = true;
    s.dispatchEvent(new KeyboardEvent('keydown', { key: key, code: key, bubbles: true, cancelable: true }));
    sending = false;
  }

  // app.js says the entry a list opens on. Here VoiceOver does, because the entry gets the focus.
  var say = FM.core.say;
  FM.core.say = function (t) {
    var on = open && open.selectedOptions[0];
    if (!on || on.text !== t) { return say.apply(this, arguments); }
  };

  // The entry the game is on, or -1. One that leads further never counts, so that it can be picked again.
  function current(s) {
    if (s.hasAttribute('data-ti-remote')) { return s.selectedIndex; }
    if (FM.ti.is(s)) { var i = parseInt(s.getAttribute('data-ti-cur'), 10); return s.options[i] ? i : -1; }
    return Array.from(s.options).findIndex(function (o) { return o.hasAttribute('selected') && !o.hasAttribute('data-sub'); });
  }

  var open = null, was = -1, waiting = false;   // the open list, its entry before any pick, whether its entries are still to come

  function begin(s) {
    var request = loading(s);
    open = s;
    if (filled(s) && !underway() && !unsure()) { ready(s); return; }
    delete s.above;
    fold(s);
    was = s.selectedIndex; waiting = true;
    // app.js replaces everything in the list.
    if (FM.ti.is(s)) {
      s.remove = function () { delete s.remove; if (document.activeElement === s) { s.focus(); } s.remove.apply(s, arguments); };
    } else {
      Object.defineProperty(s, 'innerHTML', { configurable: true, set: function (html) { delete s.innerHTML; swap(s, Array.from(s.options), made(html)); } });
    }
    if (request) { request.cancelled = false; } else if (underway()) { later(s); } else { send(s, 'Enter'); }   // closed and opened again before the entries came
  }

  // A pick that is still on its way comes first, and the page that follows it. app.js would ask too early, or not at all if
  // the game refuses that pick.
  function later(s) {
    setTimeout(function () {
      if (open !== s || !waiting) { return; }   // closed in the meantime
      if (underway()) { later(s); return; }
      FM.core.bodyRequest.then(function () { if (open === s && waiting && !loading(s)) { send(s, 'Enter'); } });
    }, 30);
  }

  // After a pick, and when the game reports a new value by itself, app.js puts a new list in place of the old one and gives it
  // the focus. That would close a list that is open and still waits for its entries, so the old one stays.
  var restore = FM.dropdown.restore, sync = FM.dropdown.syncValue;
  FM.dropdown.restore = function (s) { return s === open && waiting ? s.options[0] : restore.apply(this, arguments); };
  FM.dropdown.syncValue = function (s, text, at) {
    if (s !== open || !waiting) { sync.apply(this, arguments); return; }
    if (at && at < Number(s.getAttribute('data-fm-value-at'))) { return; }   // older than what it shows
    if (at) { s.setAttribute('data-fm-value-at', at); }
    if (s.options[0].text !== text) { s.options[0].text = text; }
  };

  // A list that is not filled has one entry, the one it shows.
  function fold(s) {
    var o = s.options[Math.max(0, s.selectedIndex)];
    s.removeAttribute('data-loaded');
    s.removeAttribute('data-path');
    if (s.options.length < 2) { return; }
    if (FM.ti.is(s)) { o.text = FM.ti.names(s)[o.index]; }
    Array.from(s.options).forEach(function (n) { if (n !== o) { n.remove(); } });
  }

  // The entries are there. Only the one the game is on stays ticked, so picking any other changes the list.
  function ready(s) {
    var at = s.options[s.selectedIndex];
    waiting = false;
    was = s.selectedIndex = current(s);
    start(s, Array.from(s.options), at);
  }

  // The entries the game sent. VoiceOver's press on an entry picks it without a word to the page. With an element inside, the
  // press comes as a click on that, which the page can stop.
  function made(html) {
    var t = document.createElement('select');
    t.innerHTML = html;
    return Array.from(t.options).map(function (o) { o.innerHTML = '<span>' + o.innerHTML + '</span>'; return o; });
  }

  // New entries for old ones. The focus moves before the old ones go. If the entry that has it just went, VoiceOver would be
  // told that the whole page has it.
  function swap(s, old, entries, at) {
    s.append.apply(s, entries);
    start(s, entries, at);
    old.forEach(function (o) { o.remove(); });
  }

  // Puts the focus on an entry: the given one, the current one or the first, unless the game does not allow it.
  function start(s, entries, at) {
    var o = at || entries.find(function (o) { return o.hasAttribute('selected'); }) || entries[0];
    if (o && o.disabled) { o = entries.find(function (o) { return !o.disabled; }); }
    (o || s).focus();
  }

  // An entry can lead further: to a second level, or to the rest of a long list. What comes next takes its place in the open
  // list. app.js would close the list and put a second level in a list of its own below, where nobody looks for it.
  function leads(o) { return o.matches('[data-sub],[data-more]') && !o.disabled; }

  function further(s, o) {
    var path = s.getAttribute('data-path') || '', all = Array.from(s.options);
    if (o.hasAttribute('data-more')) { ask(s, '/dropdown/more?id=', function (html) { var rest = made(html); swap(s, [o], rest, rest[0]); }); return; }
    ask(s, '/dropdown/expand?path=' + path + '&index=' + o.value + '&id=', function (html) {
      s.above = (s.above || []).concat({ path: path, entries: all, at: o });
      s.setAttribute('data-path', (path && path + '.') + o.value);
      swap(s, all, made(html));
    });
  }

  function back(s) {
    var to = s.above && s.above[s.above.length - 1];
    if (!to) { return; }
    ask(s, '/dropdown/collapse?path=' + to.path + '&id=', function (t) {
      if (t !== 'Submenu closed.') {   // the game has closed the list in the meantime, so the page is read again
        FM.core.say(t);
        FM.dropdown.uncertainOwner = FM.core.dd;
        FM.dropdown.cancel(true);
        return;
      }
      s.above.pop();
      s.setAttribute('data-path', to.path);
      swap(s, Array.from(s.options), to.entries, to.at);
    }, true);
  }

  // One question at a time. app.js says "Loading" if the answer takes long.
  function ask(s, url, then, always) {
    if (loading(s) || unsure()) { return; }
    var request = FM.dropdown.begin(s), owner = FM.dropdown.own();
    FM.core.requestText(url + owner).then(function (t) {
      if (!FM.dropdown.adopt(request)) { return; }   // the list was closed in the meantime
      if (!always && t.charAt(0) !== '<') { FM.core.say(t); return; }
      then(t);
      was = s.selectedIndex = current(s);
    }).catch(function (err) { if (FM.dropdown.adopt(request)) { FM.dropdown.failed(owner, 'The dropdown options', err, true); } });
  }

  // A pick with a key, a click or VoiceOver's press, before Safari acts on it. The list stays open for an entry that leads
  // further. Below the first level every other pick counts, even of the entry the game has marked, so that loses its tick.
  function picked(e, s, o) {
    if (leads(o)) { e.preventDefault(); further(s, o); } else if (s.getAttribute('data-path')) { was = s.selectedIndex = -1; }
  }

  window.addEventListener('mouseup', function (e) {
    var s = listOf(e.target), o = s && e.target.closest('option');
    if (o && e.button === 0) { picked(e, s, o); }
  }, true);

  // After every move of the focus in, into or out of a list. Safari reports no pick of the entry it remembers from before
  // the list was filled, so a pick is what changed the list by the time it closed.
  var again = 0;
  function look() {
    var on = focused.call(document), to = listOf(on), s = open;
    clearTimeout(again);
    if (s && s.contains(on) && s.matches(':open')) {
      if (on === s) { again = setTimeout(look, 100); }   // Safari does not tell when it closes a list from here
      return;
    }
    if (s) {
      open = null;
      if (filled(s) && loading(s)) { FM.dropdown.adopt(loading(s)); }   // nobody waits for the next entries any more
      if (on !== s) { leave(s, on); } else if (s.selectedIndex !== was) { pick(s); } else if (loading(s) || !FM.spmove.is(s) && filled(s)) { send(s, 'Escape'); }
    }
    if (to && to !== on) { begin(to); }
  }

  function pick(s) {
    var o = s.options[s.selectedIndex];
    if (o && leads(o)) { further(s, o); return; }   // Safari did not tell the page before it closed the list
    send(s, unsure() ? 'Escape' : 'Enter');
  }

  function leave(s, on) {
    if (s.isConnected) { s.dispatchEvent(new FocusEvent('focusout', { bubbles: true, relatedTarget: on })); }
    var first = s.isConnected && s.above && s.above[0];   // on a player card app.js keeps the entries for the next time
    if (first) { s.replaceChildren.apply(s, first.entries); s.setAttribute('data-path', first.path); delete s.above; }
    if (s.isConnected && s.matches(':open')) { s.replaceWith(s.cloneNode(true)); }
  }

  ['focusin', 'focusout'].forEach(function (type) {
    window.addEventListener(type, function (e) {
      var s = listOf(e.target), to = listOf(e.relatedTarget);
      if (!s) { return; }
      if (s === to) {
        e.stopImmediatePropagation();   // to app.js the list has the focus all along
      } else if (type === 'focusout' && to && to === e.relatedTarget) {
        // app.js keeps a list open in the game when the focus goes to another list, because the next key opens that one.
        // Here no key may follow, and page updates would wait for it.
        e.stopImmediatePropagation();
        s.dispatchEvent(new FocusEvent('focusout', { bubbles: true }));
      }
      setTimeout(look);
    }, true);
  });

  // Safari keeps a copy of the page for VoiceOver. What a list shows is renewed there when another entry is picked, but not when
  // the same entry gets a new text, like an amount after "increase". A new list in its place is read afresh. The one that has
  // the focus stays, and its entry is picked anew, which Safari reports.
  function renew(s) {
    var at = s.selectedIndex, fresh = s === document.activeElement ? s : s.cloneNode(true);
    fresh.selectedIndex = -1;
    fresh.selectedIndex = at;
    if (fresh !== s) { s.replaceWith(fresh); }
  }

  new MutationObserver(function (changes) {
    document.querySelectorAll('select[data-dd],select[data-ti]').forEach(function (s) {
      if (!s.hasAttribute('data-loaded')) { fold(s); }   // a page update leaves the entries in the list that has the focus
    });
    new Set(changes.map(function (c) {
      var n = c.target.nodeType === Node.TEXT_NODE ? c.target.parentElement : c.target;
      return c.type !== 'attributes' && n && n.closest('select');
    })).forEach(function (s) { if (s && s.isConnected && s !== open && !s.matches(':open,[data-loaded]')) { renew(s); } });
    if (!open || !open.matches(':open')) { return; }
    if (waiting && filled(open)) { ready(open); } else if (!waiting && !filled(open)) { open.focus(); begin(open); }   // a page update emptied it
  }).observe(document.getElementById('fmroot'), { childList: true, characterData: true, subtree: true, attributes: true, attributeFilter: ['data-loaded'] });

  // Before the page's own keys. An open list is Safari's business, and a closed one opens with Space or VoiceOver only.
  FM.core.keyHandlers.unshift(function (e) {
    var s = listOf(e.target), plain = !e.altKey && !e.ctrlKey && !e.metaKey;
    if (!s || sending) { return false; }
    if (e.target !== s) {
      // As on Windows, Right goes into an entry that leads further and Left goes back. A key held down does neither and picks
      // nothing: it would run through the levels.
      var enter = /^(Enter|Space)$/.test(e.code), side = /^Arrow(Left|Right)$/.test(e.code);
      if (plain && (side || enter && e.repeat)) { e.preventDefault(); }
      if (plain && !e.repeat) { if (e.code === 'ArrowLeft') { back(s); } else if (enter || side && leads(e.target)) { picked(e, s, e.target); } }
      return plain;
    }
    if (plain && s.matches(':open')) {
      // Open, but the focus went back to the list itself, where Safari does nothing with most keys.
      if (e.code !== 'Escape' && e.code !== 'Tab') { e.preventDefault(); start(s, Array.from(s.options), s.options[s.selectedIndex]); }
      return true;
    }
    if (e.code === 'ArrowDown' || e.code === 'ArrowUp') { e.preventDefault(); return plain; }
    if (!plain) { return false; }
    if (e.code === 'Enter' || e.code === 'Space' && e.repeat) { e.preventDefault(); }   // held down after a pick, Space would open it again
    if (/^(Enter|Space|Home|End)$/.test(e.code)) { return true; }
    if (e.key.length === 1) { e.preventDefault(); }
    return false;
  });
})();
