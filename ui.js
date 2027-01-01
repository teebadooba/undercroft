// The screens: Guild, map, check, fight, reward and the end. All rules live in rules/. Pictures are in art.js, sounds in sfx.js.
(function (U) {
  'use strict';
  const { Session, Store, MemoryBox, Floor, Point, Mark, Region, Villain, Skill, Relic, Item, Check, CheckState, Reward, Kit, Upgrade, Feat, Depth, School, Ability, Run, Fight, Foe, Timing, Art, Sfx, count, whole } = U;
  const params = new URLSearchParams(location.search);
  // ?seed=11 starts every run from that seed. ?fast=20 plays the pauses 20 times faster, for tests; rings keep their real speed.
  const fast = Math.max(1, Number(params.get('fast')) || 1);
  let box, canSave = true;
  try { box = window.localStorage; box.setItem('undercroft-try', '1'); box.removeItem('undercroft-try'); } catch { box = new MemoryBox(); canSave = false; }
  const session = new Session(new Store(box));
  const root = document.getElementById('page');
  /** What the current screen does with a key. Returns true if it used it. */
  let keys = () => false;
  /** Draws the current screen again after the window changes size. */
  let redraw = null;
  /** Bumped whenever the screen changes, so a pause that ends late does nothing. */
  let screen = 0;
  const wait = s => new Promise(done => setTimeout(done, s * 1000 / fast));
  const calm = matchMedia('(prefers-reduced-motion: reduce)');

  /** Builds an element. Text always goes in as text, never as HTML. */
  function h(tag, props = {}, ...kids) {
    const [name, ...classes] = tag.split('.'), e = document.createElement(name || 'div');
    if (classes.length) e.className = classes.join(' ');
    for (const [k, v] of Object.entries(props)) { if (v === undefined || v === null || v === false) continue; if (k in e && k !== 'list') e[k] = v; else e.setAttribute(k, v); }
    e.append(...kids.flat(3).filter(x => x !== null && x !== undefined && x !== false && x !== ''));
    return e;
  }
  const key = k => h('kbd', {}, k);
  const range = n => n > 1 ? `1 to ${n}` : '1';
  const tip = text => ({ 'data-tip': text });
  const color = (el, c) => { if (c) el.style.borderColor = `var(--${c})`; return el; };
  const words = {
    Ward: 'Ward soaks up damage before your health does. Yours is gone at the start of your next turn.',
    Burn: 'Burn does this much damage at the start of a turn, then fades by 1.',
    Weak: 'Weak: deals a quarter less damage. The number is how many turns are left.',
    Exposed: 'Exposed: takes half as much damage again. The number is how many turns are left.',
    Footing: 'Footing. Hits knock these bars out. When they are all gone the villain loses its next move and takes half as much damage again until then.',
    Oil: 'Lamp oil. Each step burns 1, and Flame skills use some. With none left you see one tile, villains hit harder, and things find you in the dark.',
    Health: 'Health. At 0 the run is over. Rest at a lamp to get some back.',
  };
  function bar(value, full, tone, label, tell) {
    const fill = h('i'); fill.style.width = `${Math.max(0, Math.min(100, 100 * value / full))}%`; fill.style.background = `var(--${tone})`;
    return h('.bar' + (tell && value > 0 && value <= full / 4 ? '.low' : ''), { role: 'img', ariaLabel: `${label} ${value} of ${full}`, ...(tell ? tip(tell) : {}) }, fill, h('b', {}, `${label} ${value}/${full}`));
  }
  const vitals = run => h('.row', {}, bar(run.hp, run.maxHp, 'blood', 'Health', words.Health), bar(run.oil, run.maxOil, 'lamp', 'Lamp oil', words.Oil));
  function choice(hint, name, text, tag, onclick, tone, extra = {}, icon = null) {
    return color(h('button.pick', { onclick, ...extra }, hint ? key(hint) : null, icon, h('span.grow', {}, h('b', {}, name), h('div.text', {}, text)), tag ? h('span.tag', {}, tag) : null), tone);
  }
  const plate = (name, text, tag, tone, extra, icon = null) => color(h('.card.row', {}, icon, h('.grow', {}, h('b', {}, name), h('.faint', {}, text)), tag ? h('span.faint', {}, tag) : null, extra), tone);
  const costText = s => `Costs ${s.cost} effort${s.oil > 0 ? ` and ${s.oil} oil` : ''}${s.wait > 1 ? `, then rests ${count(s.wait - 1, 'turn')}` : s.wait === 1 ? ', once a turn' : ''}.`;
  const skillIcon = (s, tall = 1.5) => Art.sprite(s.school ?? s.id, tall);
  const hero = run => 'hero-' + (run?.kit ?? session.profile.kit);
  const skillTip = (s, level) => `${s.name}${s.school ? `, ${School.name(s.school)} level ${level}` : ''}\n${s.text(level)}\n${costText(s)}${s.school && level < Run.topLevel ? `\n\nAt level ${level + 1}: ${s.text(level + 1)}` : ''}`;
  const chip = (icon, name, text) => h('span.chip', { ...tip(text), tabIndex: 0 }, icon, name);

  // Hover text. It follows the mouse and the keyboard, and sits inside an open dialog so that it is never behind one.
  const tipBox = h('div', { id: 'tip', role: 'tooltip', hidden: true });
  const hideTip = () => { tipBox.hidden = true; };
  function showTip(target) {
    const on = target.closest?.('[data-tip]'); if (!on) return hideTip();
    (on.closest('dialog') ?? document.body).append(tipBox);
    tipBox.textContent = on.dataset.tip; tipBox.hidden = false;
    const r = on.getBoundingClientRect(), t = tipBox.getBoundingClientRect(), below = r.bottom + 8 + t.height < innerHeight;
    tipBox.style.left = `${Math.max(8, Math.min(innerWidth - t.width - 8, r.left + r.width / 2 - t.width / 2))}px`;
    tipBox.style.top = `${below ? r.bottom + 8 : Math.max(8, r.top - t.height - 8)}px`;
  }
  document.addEventListener('pointerover', e => showTip(e.target));
  document.addEventListener('focusin', e => { if (e.target.matches(':focus-visible')) showTip(e.target); });
  document.addEventListener('pointerdown', hideTip);

  // Numbers and words that fly up from what they happened to, over the page, so drawing the page again does not cut them short.
  const sky = h('div', { id: 'fx', ariaHidden: 'true' }), hurtGlow = h('div', { id: 'hurt', ariaHidden: 'true' });
  document.body.append(sky, hurtGlow, tipBox);
  function fly(on, text, tone, large) {
    const r = document.querySelector(on)?.getBoundingClientRect(); if (!r) return;
    const level = [...sky.children].filter(b => b.dataset.on === on).length;
    const b = h('b' + (tone ? '.' + tone : '') + (large ? '.large' : ''), { 'data-on': on }, text); sky.append(b);
    // Yours rise from the lamplighter's head, clear of the bars. A villain's cover its picture, not its numbers.
    const mine = on === '#you';
    b.style.left = `${mine ? r.left + 12 : r.left + r.width / 2 - b.offsetWidth / 2}px`; b.style.top = `${(mine ? r.top - b.offsetHeight * 0.8 : r.top + r.height * 0.28) - level * b.offsetHeight * 0.8}px`;
    b.animate([{ transform: 'translateY(14px) scale(.6)', opacity: 0 }, { transform: 'translateY(0) scale(1.15)', opacity: 1, offset: 0.12 }, { transform: 'translateY(-6px)', opacity: 1, offset: 0.7 }, { transform: 'translateY(-34px)', opacity: 0 }], { duration: 1150 / fast }).onfinish = () => b.remove();
  }
  function jolt(on, how) {
    const e = document.querySelector(on); if (!e || calm.matches) return;
    const moves = { hit: [{ transform: 'none', filter: 'brightness(4)' }, { transform: 'translateX(9px)' }, { transform: 'translateX(-7px)', filter: 'none' }, { transform: 'none' }], lunge: [{ transform: 'none' }, { transform: 'translateY(-8px)' }, { transform: 'translateY(16px)' }, { transform: 'none' }] }[how];
    e.animate(moves, { duration: (how === 'hit' ? 240 : 420) / fast });
  }

  // What happened, kept where it can be read again. The map and the fight each keep their own list.
  let journal = [], fightLog = [];
  const write = (list, text, tone = '') => { if (text) list.push({ text, tone }); if (list.length > 80) list.shift(); };
  function logBox(list, label) {
    const box = h('.log', { role: 'log', ariaLabel: label, tabIndex: -1 }, h('b', {}, label), list.map((l, i) => h('p' + (l.tone ? '.' + l.tone : '') + (i >= list.length - 3 ? '.new' : ''), {}, l.text)));
    requestAnimationFrame(() => { box.scrollTop = box.scrollHeight; });
    return box;
  }
  /** Writes down what a run gained and lost between two moments. */
  function compare(a, b) {
    if (!a || !b || a.id !== b.id) return;
    const add = (t, c) => write(journal, t, c), left = [...a.items];
    if (b.note && b.note !== a.note) add(b.note);
    for (const id of b.items) { const i = left.indexOf(id); if (i >= 0) left.splice(i, 1); else add(`Found: ${Item.find(id).name}.`, 'moss'); }
    for (const s of b.skills) { const was = a.level(s.id); if (!was) add(`Learned ${Skill.find(s.id).name}.`, 'moss'); else if (s.level > was) add(`${Skill.find(s.id).name} is now level ${s.level}.`, 'moss'); }
    for (const s of a.skills) if (!b.level(s.id)) add(`Forgot ${Skill.find(s.id).name}.`);
    for (const id of b.relics) if (!a.relics.includes(id)) add(`Kept ${Relic.find(id).name}.`, 'moss');
    if (b.hp !== a.hp) add(b.hp > a.hp ? `${b.hp - a.hp} health back.` : `Lost ${a.hp - b.hp} health.`, b.hp > a.hp ? 'moss' : 'blood');
    if (Math.abs(b.oil - a.oil) > 1) add(b.oil > a.oil ? `${b.oil - a.oil} oil gained.` : `${a.oil - b.oil} oil used.`, 'lamp');
    if (b.embers > a.embers) { add(`${count(b.embers - a.embers, 'ember')} earned.`, 'lamp'); Sfx.play('coin'); }
  }
  /** Changes the run through the rules, and writes down what came of it. */
  function change(f) { const was = session.run; session.act(f); compare(was, session.run); }

  /** The keys that work on this screen, always in the same place. */
  function keybar(list, side) {
    const sound = () => [key('M'), `Sound: ${Sfx.on ? 'on' : 'off'}`];
    return h('.keybar' + (side ? '.inline' : ''), { id: 'keybar' }, list.map(([k, what]) => h('span', {}, [].concat(k).map(key), what)),
      h('button', { onclick: help }, key('H'), 'How to play'), h('button', { id: 'sound-key', onclick: e => { flipSound(); e.currentTarget.blur(); } }, sound()));
  }
  function setSound(on, volume = session.settings.volume ?? 0.5) {
    session.set({ sound: on, volume }); Sfx.set(on, volume); if (on) Sfx.play('menu');
    document.getElementById('sound-key')?.replaceChildren(key('M'), `Sound: ${on ? 'on' : 'off'}`);
  }
  const flipSound = () => setSound(!Sfx.on);

  function dialog(title, build, wide) {
    const d = h('dialog' + (wide ? '.wide' : '')), close = () => d.close();
    const fill = () => { hideTip(); d.replaceChildren(h('.stack', {}, h('.row', {}, h('h1.grow', {}, title), h('button', { onclick: close }, key('Esc'), 'Close')), build(fill, close))); };
    // The browser hands focus back to the button that opened it, where Enter would open it again.
    d.onclose = () => { hideTip(); document.body.append(tipBox); d.remove(); document.activeElement?.blur(); };
    fill(); document.body.append(d); d.showModal(); Sfx.play('menu');
    return d;
  }
  const ask = (title, text, yes, act) => dialog(title, (_, close) => [h('p', {}, text), h('.row', {}, h('button.danger', { onclick: () => { close(); act(); } }, yes), h('button', { onclick: close }, 'Never mind'))]);

  /** A strip of undercroft with the given pictures standing in it. */
  function scene(cast, bright) {
    const wide = 11, c = h('canvas', { width: wide * 16, height: 48 }), g = c.getContext('2d'), k = Math.max(2, Math.floor(Math.min(innerWidth * 0.5 / (wide * 16), innerHeight * 0.26 / 48)));
    for (let x = 0; x < wide; x++) { g.drawImage(Art.picture('wall'), x * 16, 0); g.drawImage(Art.picture('wall'), x * 16, 16); Art.stones(g, x * 16, 32); }
    g.fillStyle = bright ? '#0a0d1355' : '#0a0d13b0'; g.fillRect(0, 0, c.width, 48);
    for (const [id, x, y = 1.4] of cast) g.drawImage(Art.picture(id), Math.round(x * 16), Math.round(y * 16));
    c.className = 'px'; c.style.width = `${c.width * k}px`; c.style.height = `${48 * k}px`; c.setAttribute('aria-hidden', 'true');
    return h('.scene', {}, c);
  }

  const pages = { guild, map, fight, check, reward, over };
  function show() { screen += 1; keys = () => false; redraw = null; hideTip(); document.body.className = 'page-' + session.page; pages[session.page](); window.scrollTo(0, 0); }
  const act = f => { change(f); show(); };

  document.addEventListener('keydown', e => {
    if (document.querySelector('dialog[open]') || e.ctrlKey || e.altKey || e.metaKey || /^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName)) return;
    // Enter and Space on a focused button press that button, unless a ring is waiting for the tap.
    if ((e.key === 'Enter' || e.key === ' ') && e.target.tagName === 'BUTTON' && !document.getElementById('ring')) return;
    const k = e.key.length === 1 ? e.key.toLowerCase() : e.key;
    if (!document.getElementById('ring') && !e.repeat && (k === 'h' || k === '?')) { help(); e.preventDefault(); return; }
    if (k === 'm' && !e.repeat) { flipSound(); return; }
    if (keys(k, e)) e.preventDefault();
  });
  let sizing; addEventListener('resize', () => { clearTimeout(sizing); sizing = setTimeout(() => { if (redraw && !document.getElementById('ring')) redraw(); }, 120); });

  // Guild
  let shelf = 'Training';
  function guild() {
    const p = session.profile, underway = session.isUnderway, n = session.run?.floorNumber;
    const start = () => { session.begin(params.has('seed') ? Number(params.get('seed')) : undefined); journal = []; write(journal, `Floor 1, ${Region.floorName(1)}`, 'turn'); write(journal, session.run.note); Sfx.play('door'); show(); };
    const goOn = () => { Sfx.play('door'); session.turnPage(); show(); };
    const primary = underway ? goOn : start;
    const goods = Upgrade.all.filter(u => ({ training: 'Training', kit: 'Training', skill: 'Skills', relic: 'Relics' })[u.kind.k] === shelf);
    const wares = shelf === 'Feats'
      ? Feat.all.map(f => plate(f.name, f.text, p.feats.includes(f.id) ? 'Done' : `${f.embers} embers`, p.feats.includes(f.id) ? 'moss' : null))
      : goods.map(u => {
        const price = p.price(u), school = u.kind.k === 'skill' ? Skill.find(u.kind.v).school : null;
        const icon = school ? Art.sprite(school, 1.5) : u.kind.k === 'relic' ? Art.sprite('relic', 1.5) : u.kind.k === 'kit' ? Art.sprite('hero-' + u.kind.v, 2) : null;
        return plate(u.name, u.text, school ? School.name(school) : u.prices.length > 1 ? `${p.rank(u.id)} of ${u.prices.length}` : '', price === null ? 'moss' : school,
          price === null ? h('b.moss', {}, 'Yours') : p.canBuy(u) ? h('button.main', { id: 'buy-' + u.id, ariaLabel: `Buy ${u.name} for ${price} embers`, onclick: () => { const y = scrollY; Sfx.play('coin'); session.buy(u); show(); scrollTo(0, y); } }, `Buy ${price}`) : h('span.faint', { id: 'buy-' + u.id }, `${price} embers`), icon);
      });
    root.replaceChildren(h('.stack', {},
      h('.row', {}, h('h1.grow', {}, 'Undercroft'), h('button', { onclick: settings }, 'Settings'), h('button', { onclick: saves }, 'Save file')),
      session.notice ? h('p.lamp', { id: 'notice' }, session.notice) : null,
      canSave ? null : h('p.blood', {}, 'This browser is not letting the page save. Progress will be lost when the tab closes.'),
      scene([['lit', 1], ['door', 5, 1], [hero(underway ? session.run : null), 6.6], ['lit', 9]], true),
      h('p', { style: 'text-align:center' }, p.runs === 0 ? 'Nine floors down, nine lamps gone out. Go and light them.' : `${count(p.runs, 'run')}, ${count(p.wins, 'win')}. Deepest floor: ${p.bestFloor}.`),
      h('.row', { style: 'justify-content:center' }, h('button.main.big', { id: 'begin', onclick: primary }, key('Enter'), underway ? `Go on, floor ${n}` : 'Go down'),
        underway ? h('button', { onclick: () => ask('Start over?', 'The run you are on ends without paying its embers.', 'Start a new run', start) }, 'New run') : null),
      h('h2', {}, underway ? 'Next run, begin with' : 'Begin with'),
      h('.shop', {}, Kit.all.filter(k => p.has(k.id)).map(k => choice(null, k.name, `${k.text} ${School.line(k.id)}`, p.kit === k.id ? 'Chosen' : '', () => { session.pickKit(k.id); show(); Sfx.play('menu'); }, p.kit === k.id ? 'lamp' : null, {}, Art.sprite('hero-' + k.id, 3)))),
      p.deepest > 0 ? [h('.row', {}, h('h2', {}, `Depth ${p.depth}`), h('button', { ariaLabel: 'Shallower', disabled: p.depth <= 0, onclick: () => { session.pickDepth(p.depth - 1); show(); } }, '−'), h('button', { ariaLabel: 'Deeper', disabled: p.depth >= p.deepest, onclick: () => { session.pickDepth(p.depth + 1); show(); } }, '+')),
        h('p.faint', {}, p.depth === 0 ? 'The usual dangers.' : `${Depth.rules.slice(0, p.depth).join(' ')} Embers are worth ${15 * p.depth}% more.`)] : null,
      h('.row', {}, h('h2.grow', {}, 'The Guild'), h('b.lamp', { id: 'embers' }, `${p.embers} embers to spend`)),
      h('p.faint', {}, 'Every run pays embers, however it ends. What you buy here is yours for good.'),
      h('.row', {}, ['Training', 'Skills', 'Relics', 'Feats'].map(s => color(h('button', { onclick: () => { const y = scrollY; shelf = s; show(); scrollTo(0, y); } }, s), s === shelf ? 'lamp' : null))),
      h('.shop', {}, wares)), keybar([['Enter', underway ? 'Go on with your run' : 'Start a run'], ['Tab', 'Next button']]));
    keys = k => { if (k === 'Enter') primary(); else return false; return true; };
    if (!session.settings.seenHelp) { session.set({ seenHelp: true }); help(); }
  }
  function help() {
    if (document.querySelector('dialog[open]')) return;
    const ring = h('canvas', { width: 300, height: 300, style: 'width:9rem;height:9rem;flex:none', ariaHidden: 'true' }), g = ring.getContext('2d'), began = performance.now();
    const lesson = (picture, title, ...text) => h('.card', {}, picture, h('div', {}, h('h2', {}, title), text));
    const pic = id => Art.sprite(id, 3);
    dialog('How to play', () => h('.lesson', {},
      h('.card.full', {}, ring, h('div', {}, h('h2', {}, 'The ring: press Space when it reaches the white line'),
        h('p', {}, 'Every hit and every block opens a closing ring. Press ', key('Space'), 'or click anywhere. On the line is perfect, in the pale band is good, and anything else is a miss.'),
        h('p.faint', {}, 'A miss still hits, for the number shown. Good hits do a quarter more and perfect hits half more. A good block takes a third off a blow, and a perfect block two thirds. You can slow the rings or turn them off in Settings.'))),
      lesson(pic(hero()), 'The map', h('p', {}, key('Arrows'), 'or ', key('WASD'), 'or click a tile. ', key('E'), 'walks on to somewhere new.'), h('p.faint', {}, 'Each step burns 1 lamp oil. Find the stairs. An unlit lamp gives oil, then a rest or practice.')),
      lesson(pic('nipper'), 'Fights', h('p', {}, 'You have 3 effort a turn. ', key('1'), 'to ', key('7'), 'use skills, ', key('Tab'), 'changes target, ', key('Enter'), 'ends the turn.'), h('p.faint', {}, 'Each villain shows its next move. Guard gives Ward, which soaks up damage.')),
      lesson(pic('triphammer'), 'Footing', h('p', {}, 'The pale bars under a villain are its footing. Knock them all out and it loses its next move.'), h('p.faint', {}, 'It also takes half as much damage again until it stands up.')),
      lesson(pic('check'), 'Checks and chests', h('p', {}, 'Something odd is a choice. You see the odds and both results before you roll.'), h('p.faint', {}, 'Chests hold an item or a relic. Relics work by themselves.')),
      h('.card.full', {}, pic('lit'), h('div', {}, h('h2', {}, 'What you keep'),
        h('p', {}, 'When a run ends, skills, relics and items are gone. Embers, and everything you buy with them at the Guild, are yours for good.'),
        h('p.faint', {}, 'The game saves after every step, so you can close it at any time. Press H to see this again, and point at anything for more about it.')))), true);
    (function frame() {
      if (!ring.isConnected) return;
      const t = (performance.now() - began) / 1000 % 2.1, left = Math.max(0, 1 - t / 1.2), on = t >= 1.2;
      g.clearRect(0, 0, 300, 300); g.textAlign = 'center';
      const circle = (r, w, s, a = 1) => { g.globalAlpha = a; g.lineWidth = w; g.strokeStyle = s; g.beginPath(); g.arc(150, 150, r, 0, 7); g.stroke(); g.globalAlpha = 1; };
      circle(66, 30, '#ffc752', 0.25); circle(66, 5, '#f5eddb'); circle(66 + 76 * left, 8, on ? '#7dc778' : '#ffc752');
      g.fillStyle = on ? '#7dc778' : '#f5eddb'; g.font = '700 30px "Segoe UI", sans-serif'; g.fillText(on ? 'Now!' : 'wait', 150, 160);
      requestAnimationFrame(frame);
    })();
  }
  function settings() {
    dialog('Settings', (fill, close) => {
      const s = session.settings, tick = (id, label, text, on, disabled, change) => h('label.tick', {}, h('input', { type: 'checkbox', id, checked: on, disabled, onchange: e => { change(e.target.checked); fill(); } }), h('span', {}, h('b', {}, label), h('div.faint', {}, text)));
      return [tick('sound', 'Sound', 'Short effects for steps, hits, blocks and the rest. The M key does the same.', !!s.sound, false, setSound),
        h('label.row', {}, h('b', {}, 'Volume'), h('input', { type: 'range', id: 'volume', min: 0, max: 1, step: 0.05, value: s.volume ?? 0.5, disabled: !s.sound, onchange: e => { setSound(true, Number(e.target.value)); Sfx.play('hit'); } })),
        tick('timing', 'Timing rings', 'With rings off, every hit and block counts as a good one, so only your choices matter.', s.timing, false, v => session.set({ timing: v })),
        tick('slow', 'Slower rings', 'Half as much time again, and a wider band.', s.slow, !s.timing, v => session.set({ slow: v })),
        h('button.danger', { onclick: () => { close(); ask('Erase everything?', 'Ends the current run and gives up every ember, feat and purchase. This cannot be undone.', 'Erase everything', () => { session.eraseEverything(); show(); }); } }, 'Erase everything')];
    });
  }
  function saves() {
    dialog('Save file', (_, close) => {
      const said = h('p.lamp', { role: 'status' });
      // Some places refuse a download without saying so (a page shown inside another app, some phone browsers), so the same save is always offered as text too.
      const text = h('textarea', { id: 'save-text', readOnly: true, rows: 4, hidden: true, ariaLabel: 'Your save, as text', onfocus: e => e.target.select() });
      const copy = h('button', { id: 'copy', hidden: true, onclick: async () => {
        let done = false;
        try { await navigator.clipboard.writeText(text.value); done = true; } catch { text.focus(); text.select(); try { done = document.execCommand('copy'); } catch { done = false; } }
        said.textContent = done ? 'Copied. Paste it somewhere safe, such as a note or an email to yourself.' : 'Copying was refused here. Select the text above and copy it by hand.';
      } }, 'Copy save text');
      const load = words => {
        if (session.importText(words.trim())) { close(); session.notice = 'Save file imported.'; show(); } else said.textContent = 'That is not an Undercroft save. Nothing was changed.';
      };
      const paste = h('textarea', { id: 'paste', rows: 3, ariaLabel: 'Save text to load', placeholder: 'Or paste save text here' });
      return [h('p', {}, 'Progress is kept in this browser. Export a copy to keep it safe or to move it to another browser.'),
        h('.row', {}, h('button.main', { id: 'export', onclick: () => {
          const save = session.exportText();
          text.value = save; text.hidden = copy.hidden = false;
          try {
            const url = URL.createObjectURL(new Blob([save], { type: 'application/json' }));
            h('a', { href: url, download: 'undercroft-save.json' }).click(); setTimeout(() => URL.revokeObjectURL(url), 10000);
          } catch { /* The text below still works. */ }
          said.textContent = 'Look for undercroft-save.json in your downloads. If no file arrived, press Copy save text and paste it somewhere safe.';
        } }, 'Export'), copy),
        text,
        h('label.stack', {}, 'Import a save file. This replaces what is here now.', h('input', { type: 'file', id: 'import', accept: '.json,application/json', onchange: async e => {
          const file = e.target.files[0]; if (file) load(await file.text());
        } })),
        paste, h('button', { id: 'load', onclick: () => load(paste.value) }, 'Load pasted text'), said];
    });
  }

  // Map
  const pictureOf = m => m.kind.k === 'foes' ? m.kind.ids[0] : m.kind.k === 'item' ? 'item' : m.kind.k;
  function map() {
    const here = screen, canvas = h('canvas', { width: Floor.width * 16, height: Floor.height * 16, ariaHidden: 'true' }), board = h('.board', { id: 'board' }), side = h('.side');
    root.replaceChildren(h('.map', {}, h('.boardwrap', {}, canvas, board), side));
    /** A villain that was picked out. Walking into a fight always takes a second press. */
    let facing = null, walk = null, leaving = false;
    const foeAt = p => session.run.floor.visibleMarks.find(m => Point.same(m.at, p) && Mark.isFoe(m));

    function paint() {
      const run = session.run, f = run.floor, g = canvas.getContext('2d'), marks = f.visibleMarks, tiles = [], dpr = devicePixelRatio || 1;
      // Every picture pixel is a whole number of screen pixels, as many as fit.
      const t = Math.max(1, Math.floor((innerHeight - 14) * dpr / (Floor.height * 16))) * 16 / dpr;
      canvas.style.width = `${t * Floor.width}px`; canvas.style.height = `${t * Floor.height}px`; canvas.className = 'px'; board.style.setProperty('--t', `${t}px`);
      for (let y = 0; y < Floor.height; y++) for (let x = 0; x < Floor.width; x++) {
        const p = Point(x, y), seen = f.isSeen(p), open = f.isOpen(p), m = marks.find(m => Point.same(m.at, p)), X = x * 16, Y = y * 16, at = Point.same(p, run.at);
        const near = Point.steps(p, run.at) <= 3 && !run.isDark;
        if (!seen) Art.fog(g, X, Y); else if (!open) g.drawImage(Art.picture('wall'), X, Y); else Art.stones(g, X, Y);
        const first = seen && Point.same(p, f.start) && !m;
        if (first) g.drawImage(Art.picture('door'), X, Y);
        if (seen && !near) { g.fillStyle = '#0a0d1380'; g.fillRect(X, Y, 16, 16); }
        const boss = m?.kind.k === 'foes' && Villain.find(m.kind.ids[0]).isBoss;
        if (m) {
          g.drawImage(Art.picture(pictureOf(m)), X, Y);
          if (m.kind.elite || boss) { g.strokeStyle = Art.palette.y; g.strokeRect(X + 0.5, Y + 0.5, 15, 15); }
        }
        if (at) {
          if (!run.isDark) { const glow = g.createRadialGradient(X + 8, Y + 8, 2, X + 8, Y + 8, 26); glow.addColorStop(0, '#ffc75266'); glow.addColorStop(1, '#ffc75200'); g.fillStyle = glow; g.fillRect(X - 24, Y - 24, 64, 64); }
        }
        const says = at ? 'You' : m ? Mark.name(m) + (m.kind.k === 'foes' ? `\n${threat(m)} Click once to look, and again to fight.` : { check: '\nA choice, and a roll of the die.', item: `\n${m.kind.k === 'item' ? Item.find(m.kind.id).text : ''}`, chest: '\nHolds an item or a relic.', lamp: '\nLight it for oil, then rest or practise.', stairs: '\nThe way on. Press G when you stand here.' }[m.kind.k]) : first ? 'The way you came in.' : null;
        const tile = h('.tile' + (seen && open ? '.floor' : '') + (facing && Point.same(facing.at, p) ? '.picked' : ''), { onclick: () => tap(p), ...(says ? tip(says) : {}) });
        if (m?.kind.k === 'foes' && m.kind.ids.length > 1) tile.append(h('sup', {}, m.kind.ids.length));
        tiles.push(tile);
      }
      // The lamplighter last, so that no tile's glow or stone covers them.
      g.drawImage(Art.picture(hero(run)), run.at.x * 16, run.at.y * 16);
      board.replaceChildren(...tiles);
    }
    function draw() {
      if (here !== screen) return;
      hideTip(); paint();
      const run = session.run, f = run.floor, way = f.wayOn(run.at), block = inTheWay(), toStairs = f.isSeen(f.stairs) && f.path(run.at, f.stairs);
      const hint = run.isDark ? 'Your lamp is out. Villains hit harder, and something may find you.' : run.canDescend ? 'You are at the stairs. Going down gives back 15 oil.' : block ? 'Something stands between you and the rest of this floor.' : run.oil <= 15 ? 'Your lamp is low. Look for the stairs or the unlit lamp.' : 'Find the stairs down. Each step burns 1 oil.';
      const legend = [['check', 'A choice'], ['chest', 'Chest'], ['item', 'Item'], ['lamp', 'Unlit lamp'], ['stairs', 'Stairs']];
      side.replaceChildren(...[
        h('.row', {}, h('.grow', {}, h('b.lamp', {}, `Floor ${run.floorNumber} of ${Region.lastFloor}`), h('h1', {}, Region.floorName(run.floorNumber))), h('b.lamp', tip('Embers. You are paid these when the run ends, however it ends.'), count(run.embers, 'ember'))),
        vitals(run),
        facing ? h('.card.row', { id: 'facing' }, facing.kind.ids.map(id => Art.sprite(id, 3)), h('.grow', {}, h('b', {}, Mark.name(facing)), h('p.faint', {}, threat(facing))), h('button.danger', { id: 'fight', onclick: fightIt }, key('Enter'), 'Fight'))
          : h('p.note' + (run.isDark || run.oil <= 15 ? '.lamp' : ''), { id: 'note' }, hint),
        h('.row', {},
          run.canDescend ? h('button.main', { id: 'descend', onclick: descend }, key('G'), 'Go down the stairs') : null,
          way ? h('button', { id: 'explore', onclick: explore }, key('E'), 'Explore') : block && !facing ? h('button', { onclick: explore }, key('E'), 'Face it') : null,
          !run.canDescend && toStairs ? h('button', { id: 'stairs', onclick: stairs }, key('T'), 'Walk to the stairs') : null,
          h('button', { id: 'pack', onclick: pack }, key('P'), `Pack ${run.items.length}/${run.pocket}`),
          h('button', { onclick: leave, ...tip('Back to the Guild. Your run is kept, and you can go on with it.') }, key('Esc'), 'Guild')),
        h('.row.tight', {}, run.skills.map(s => chip(skillIcon(Skill.find(s.id)), `${Skill.find(s.id).name} ${s.level}`, skillTip(Skill.find(s.id), s.level)))),
        run.relics.length || run.items.length ? h('.row.tight', {}, run.relics.map(id => chip(Art.sprite('relic', 1.5), Relic.find(id).name, `Relic: ${Relic.find(id).name}\n${Relic.find(id).text}`)), run.items.map(id => chip(Art.sprite(id, 1.5), Item.find(id).name, `Item: ${Item.find(id).name}\n${Item.find(id).text}`))) : null,
        logBox(journal, 'What happened'),
        h('.legend.faint', {}, h('span', {}, 'Gold frame: hardened, or a boss'), legend.map(([id, name]) => h('span', {}, Art.sprite(id, 1), name))),
        keybar([[['Arrows', 'WASD'], 'Move'], ['Click', 'Walk there']], true)].filter(Boolean));
    }
    if (!journal.length) { const { run } = session; write(journal, `Floor ${run.floorNumber}, ${Region.floorName(run.floorNumber)}`, 'turn'); write(journal, run.note || 'You go on from where you left off.'); }
    redraw = draw;
    function threat(m) {
      const { ids, elite } = m.kind;
      return ids.some(id => Villain.find(id).isBoss) ? 'Guards the stairs. Be ready.' : elite ? 'Tougher than most. Drops a relic.' : ids.length === 1 ? 'Alone.' : `${ids.length} of them.`;
    }
    /** The nearest villain, when there is nowhere new to go without a fight. */
    function inTheWay() {
      const run = session.run, f = run.floor;
      if (f.wayOn(run.at) || (f.isSeen(f.stairs) && (Point.same(run.at, f.stairs) || f.path(run.at, f.stairs)))) return null;
      return f.visibleMarks.filter(Mark.isFoe).map(m => [m, f.path(run.at, m.at)?.length]).filter(x => x[1]).sort((a, b) => a[1] - b[1])[0]?.[0] ?? null;
    }
    async function follow(path) {
      const mine = walk = {};
      facing = null;
      for (const p of path) {
        let stop = false;
        change(run => { stop = run.step(p); });
        Sfx.play('step'); draw();
        if (session.run.stage !== 'map') { leaving = true; walk = null; Sfx.play('door'); await wait(0.45); if (here === screen) { session.turnPage(); show(); } return; }
        await wait(0.11);
        if (stop || walk !== mine || here !== screen) break;
      }
      if (walk === mine) walk = null;
    }
    function tap(p) {
      if (leaving) return;
      if (walk) { walk = null; return; } // A click while walking stops the walk.
      const run = session.run, foe = foeAt(p), path = run.floor.path(run.at, p);
      if (foe) {
        if (facing?.id === foe.id) return fightIt();
        facing = path ? foe : null; draw(); return;
      }
      if (path) follow(path); else if (facing) { facing = null; draw(); }
    }
    function fightIt() { if (facing && !walk && !leaving) follow(session.run.floor.path(session.run.at, facing.at)); }
    function explore() {
      if (walk || leaving) return;
      const run = session.run, way = run.floor.wayOn(run.at);
      if (way) follow(way); else { facing = inTheWay(); draw(); }
    }
    function stairs() { if (!walk && !leaving) tap(session.run.floor.stairs); }
    function descend() {
      if (walk || leaving || !session.run.canDescend) return;
      write(journal, `Floor ${session.run.floorNumber + 1}, ${Region.floorName(session.run.floorNumber + 1)}`, 'turn'); change(r => r.descend()); Sfx.play('descend'); show();
    }
    function leave() { if (!leaving) { walk = null; session.leave(); show(); } }
    function pack() {
      if (walk || leaving) return;
      dialog('Your pack', (fill, close) => {
        const run = session.run;
        return [h('.row', {}, h('span.grow', {}, h('b', {}, 'In checks: '), Ability.allCases.map(a => `${Ability.name(a)} +${run.abilities[a]}`).join(', ')), h('button.danger', { onclick: () => { close(); ask('Give up this run?', `This ends the run here, on floor ${run.floorNumber}. You keep the embers you earned, and lose the skills, relics and items.`, 'Give up', () => { session.act(r => r.giveUp()); session.turnPage(); show(); }); } },'Give up this run')),
          h('h2', {}, `Items, ${run.items.length} of ${run.pocket}`), run.items.length ? null : h('p.faint', {}, 'Nothing in your pocket yet.'),
          run.items.map((id, i) => plate(Item.find(id).name, Item.find(id).text, '', null, run.canUseItem(i) ? h('button.main', { onclick: () => { change(r => r.useOnMap(i)); Sfx.play('heal'); draw(); fill(); } }, 'Use') : h('span.faint', {}, Item.find(id).worksInFight ? 'In a fight' : ''), Art.sprite(id, 2))),
          h('h2', {}, `Skills, ${run.skills.length} of ${Run.slots}`), run.skills.map(s => plate(Skill.find(s.id).name, `${Skill.find(s.id).text(s.level)} ${costText(Skill.find(s.id))}`, `Level ${s.level}`, Skill.find(s.id).school, null, skillIcon(Skill.find(s.id), 2))),
          h('h2', {}, `Relics, ${run.relics.length}`), run.relics.length ? run.relics.map(id => plate(Relic.find(id).name, Relic.find(id).text, '', null, null, Art.sprite('relic', 2))) : h('p.faint', {}, 'Hardened villains, bosses and some chests give relics.')];
      }, true);
    }
    const ways = { ArrowUp: [0, -1], w: [0, -1], ArrowDown: [0, 1], s: [0, 1], ArrowLeft: [-1, 0], a: [-1, 0], ArrowRight: [1, 0], d: [1, 0] };
    keys = (k, e) => {
      const go = ways[k];
      if (go) {
        if (walk || leaving) return true;
        const run = session.run, p = Point(run.at.x + go[0], run.at.y + go[1]), foe = foeAt(p);
        if (!run.floor.isOpen(p)) return true;
        // Holding a key down never starts a fight.
        if (foe) { if (facing?.id === foe.id) { if (!e.repeat) fightIt(); } else { facing = foe; draw(); } } else follow([p]);
        return true;
      }
      if (e.repeat) return true;
      const act = { e: explore, t: stairs, g: descend, p: pack, Escape: leave, Enter: () => facing ? fightIt() : descend() }[k];
      if (!act) return false;
      act(); return true;
    };
    draw();
  }

  // Checks
  function check() {
    const here = screen, run = session.run, state = run.check, c = CheckState.check(state);
    let close = false;
    const head = [vitals(run), h('.row', {}, Art.sprite('check', 3), h('h1.grow', {}, c.title)), h('p', {}, c.text)];
    const put = (list, ...kids) => root.replaceChildren(h('.stack.narrow', {}, head, kids), keybar(list));
    function choices() {
      put([[range(c.ways.length), 'Pick a way'], ['L', 'Lamp closer']], color(h('button.pick', { id: 'closer', disabled: run.oil < Run.lampOil, ariaPressed: String(close), onclick: toggle }, key('L'), h('span.grow', {}, h('b', {}, `Hold the lamp closer: ${close ? 'yes' : 'no'}`), h('div.faint', {}, `Spend ${Run.lampOil} oil for +${Run.lampBonus} on the die`))), close ? 'lamp' : null),
        c.ways.map((way, i) => {
          const odds = Math.round(run.odds(way, close) * 100);
          return color(h('button.pick', { id: `way-${i}`, disabled: !run.canTry(way, close), onclick: () => attempt(i) }, key(i + 1),
            h('span.grow', {}, h('b', {}, way.label), way.oil > 0 ? h('div.lamp', {}, `Costs ${way.oil} oil`) : null,
              h(way.bad ? 'div.moss' : 'div.faint', {}, (way.bad ? 'If it works: ' : '') + way.good.summary), way.bad ? h('div.blood', {}, 'If not: ' + way.bad.summary) : null),
            way.ability ? h('span', { style: 'text-align:right' }, h('div.odds.' + (odds >= 60 ? 'moss' : odds >= 40 ? 'lamp' : 'blood'), {}, `${odds}%`), h('div.faint', {}, `${Ability.name(way.ability)} +${run.bonus(way, close)}`)) : h('span.faint', {}, 'No roll')));
        }));
      keys = (k, e) => { if (e.repeat) return true; if (k === 'l') toggle(); else if (c.ways[k - 1]) attempt(k - 1); else return false; return true; };
    }
    function toggle() { if (run.oil >= Run.lampOil) { close = !close; Sfx.play('menu'); choices(); } }
    async function attempt(i) {
      if (!run.canTry(c.ways[i], close)) return;
      change(r => r.attempt(i, close));
      const { check: { result } } = session.run;
      head[0] = vitals(session.run);
      if (result.die !== null) {
        keys = () => true;
        const die = h('.die'); Sfx.play('dice');
        put([], h('b.lamp', {}, c.ways[i].label), h('.row', {}, die, h('h1', {}, 'Rolling')));
        for (let n = 0; n < 10; n++) { die.textContent = 1 + Math.floor(Math.random() * 20); await wait(0.05 + n * 0.012); if (here !== screen) return; }
        Sfx.play(result.passed ? 'heal' : 'miss');
      }
      settled();
    }
    function settled() {
      const state = session.run.check, r = state.result, way = c.ways[r.way], outcome = CheckState.outcome(state), tone = r.passed ? 'moss' : 'blood';
      const die = h('.die', {}, r.die); die.style.background = `var(--${tone})`;
      const on = () => { write(journal, `${c.title}: ${way.label}.${r.die === null ? '' : r.passed ? ' It worked.' : ' It did not work.'}`, r.passed ? '' : 'blood'); act(x => x.finishCheck()); };
      put([['Enter', 'Go on']], h('b.lamp', {}, way.label), r.die === null ? null : h('.row', {}, die, h('div', {}, h('h1', {}, r.passed ? 'It works' : 'It does not work'), h('span.faint', {}, `${r.die} on the die + ${r.bonus} = ${r.die + r.bonus}, needed ${way.target}`))),
        h('p', {}, outcome.text), h('b.' + tone, {}, outcome.summary), h('button.main', { id: 'go-on', onclick: on }, key('Enter'), 'Go on'));
      keys = (k, e) => { if ((k === 'Enter' || k === ' ') && !e.repeat) { on(); return true; } return false; };
    }
    if (state.result) settled(); else choices();
  }

  // Rewards
  function reward() {
    const run = session.run, r = run.rewards[0], kind = r.kind.k;
    let squeezing = null;
    const line = { skill: `${run.skills.length} of ${Run.slots} skills known. One you know gets better.`, relic: 'Relics work all by themselves, for the rest of the run.', item: `${run.items.length} of ${run.pocket} in your pocket.`, practise: 'It goes up a level.', lamp: `Rest here, or practise by its light. You have ${run.hp} of ${run.maxHp} health.` }[kind];
    const icon = o => o.k === 'skill' || o.k === 'practise' ? skillIcon(Skill.find(o.id), 3) : Art.sprite(o.k === 'item' ? o.id : o.k === 'rest' ? 'heart' : 'relic', 3);
    function describe(o) {
      const s = o.k === 'skill' || o.k === 'practise' ? Skill.find(o.id) : null, has = s && run.level(o.id);
      switch (o.k) {
        case 'skill': return [s.name, `${s.text(has + 1)}\n${costText(s)}`, has > 0 ? `Level ${has} to ${has + 1}` : `New, ${School.name(s.school)}`, s.school];
        case 'practise': return [s.name, `Now: ${s.text(has)}\nThen: ${s.text(has + 1)}`, `Level ${has} to ${has + 1}`, s.school];
        case 'relic': return [Relic.find(o.id).name, Relic.find(o.id).text, ['Common', 'Uncommon', 'Rare'][Relic.find(o.id).rarity - 1]];
        case 'item': return [Item.find(o.id).name, Item.find(o.id).text];
        case 'rest': return ['Rest', `Heal ${Math.min(run.restHeals, run.maxHp - run.hp)}.`, '', 'blood'];
      }
    }
    const row = (hint, [name, text, tag, tone], onclick, id, pic) => choice(hint, name, text, tag, onclick, tone, { id }, pic);
    const pick = o => { if (run.needsRoom(o)) { squeezing = o; Sfx.play('menu'); draw(); } else { Sfx.play('heal'); act(x => x.take(o)); } };
    const swap = i => { Sfx.play('heal'); act(x => x.take(squeezing, i)); };
    const skip = () => { Sfx.play('menu'); act(x => x.skip()); }, reroll = () => { Sfx.play('dice'); act(x => x.reroll()); }, back = () => { squeezing = null; draw(); };
    const canReroll = run.rerolls > 0 && Reward.canReroll(r);
    function draw() {
      let list;
      if (!squeezing) {
        list = r.offers.map(o => () => pick(o));
        root.replaceChildren(h('.stack.narrow', {}, vitals(run), h('.row', {}, Art.sprite({ lamp: 'lit', item: 'item', relic: 'chest' }[kind] ?? hero(run), 3), h('.grow', {}, h('h1', {}, Reward.title(r)), h('p.faint', {}, line))), r.offers.map((o, i) => row(i + 1, describe(o), list[i], `offer-${i}`, icon(o))),
          h('.row', {}, h('button', { id: 'skip', onclick: skip }, key('0'), 'Take nothing'), canReroll ? h('button', { onclick: reroll }, key('R'), `Look again (${run.rerolls})`) : null)),
          keybar([[range(list.length), 'Take it'], ['0', 'Take nothing']]));
      } else {
        const skill = squeezing.k === 'skill', held = skill ? run.skills : run.items;
        list = held.map((_, i) => () => swap(i));
        const [name, text, tag, tone] = describe(squeezing);
        root.replaceChildren(h('.stack.narrow', {}, h('h1', {}, skill ? 'Forget which skill?' : 'Leave which item?'), h('p.faint', {}, 'To make room for:'), plate(name, text, tag, tone, null, icon(squeezing)),
          held.map((x, i) => row(i + 1, skill ? [Skill.find(x.id).name, Skill.find(x.id).text(x.level), `Level ${x.level}`, Skill.find(x.id).school] : [Item.find(x).name, Item.find(x).text], list[i], `leave-${i}`, skill ? skillIcon(Skill.find(x.id), 2) : Art.sprite(x, 2))),
          h('button', { onclick: back }, key('0'), 'Back')), keybar([[range(list.length), 'Let it go'], ['0', 'Back']]));
      }
      keys = (k, e) => {
        if (e.repeat) return true;
        if (list[k - 1]) list[k - 1](); else if (k === '0') squeezing ? back() : skip(); else if (k === 'Escape' && squeezing) back(); else if (k === 'r' && canReroll && !squeezing) reroll(); else return false;
        return true;
      };
    }
    draw();
  }

  // Fights, shown one thing at a time. The rules are always ahead; this catches up at a pace the eye can follow.
  /** What a villain's next move does besides damage, in words a new player can use. */
  function effects(m) {
    return [m.heavy ? 'Timing cannot soften this. Ward can.' : '', m.exposed ? `Makes you Exposed for ${count(m.exposed, 'turn')}` : '', m.weak ? `Makes you Weak for ${count(m.weak, 'turn')}` : '', m.burn ? `Sets ${m.burn} Burn on you` : '', m.oil ? `Spills ${m.oil} oil` : '',
      m.ward ? `Gains ${m.ward} Ward` : '', m.heal ? `Heals ${m.heal}` : '', m.might ? `Hits ${m.might} harder from now on` : '', m.calls ? `Calls a ${Villain.find(m.calls).name}` : '', m.kind === 'ready' ? 'No blow this turn. The next one is big.' : '', m.kind === 'rest' ? 'No blow this turn.' : ''].filter(Boolean).join('. ');
  }
  function fight() {
    const here = screen, live = () => here === screen, began = session.run;
    let look = session.run.look, line = '', acting = null, aim = null, busy = true, turn = session.run.fight.turn, timed = null, snug = false;
    fightLog = [];
    const say = (text, tone) => write(fightLog, text, tone);
    const target = () => { const up = Fight.standing(session.run.fight); return up.some(e => e.id === aim) ? aim : up[0]?.id ?? null; };
    const chips = (x, extra = []) => h('.chips', {}, [['Ward', x.ward, 'steel'], ['Burn', x.burn, 'lamp'], ['Weak', x.weak, 'steel'], ['Exposed', x.exposed, 'blood']].filter(c => c[1] > 0).map(([w, n, tone]) => h('span.' + tone, tip(words[w]), `${w} ${n}`)), extra);
    const you = '#you', foeBox = id => `#foe-${id}`;

    function draw() {
      if (!live()) return;
      hideTip();
      const run = session.run, f = run.fight, chosen = target(), aimed = Fight.foe(f, chosen), ready = !busy && run.stage === 'fight';
      const shown = look.foes.filter(e => e.hp > 0 || acting === e.id || e.fell);
      const cards = shown.map(e => {
        const n = Foe.next(e), blow = run.incoming(e), boss = Villain.find(e.kind).isBoss, attack = n.kind === 'attack', side = effects(n);
        const blowTip = n.heavy ? `${blow} damage, less your Ward.` : `Missed block ${blow}, good ${whole(blow * Timing.block.good)}, perfect ${whole(blow * Timing.block.perfect)}${n.hits > 1 ? ' for each blow' : ''}. Ward comes off that. A perfect block also stops anything else the blow does.`;
        return h(`.card.foe${ready && chosen === e.id ? '.aimed' : ''}${acting === e.id ? '.acting' : ''}${e.hp > 0 ? '' : '.down'}${e.broken ? '.broken' : ''}`, { id: `foe-${e.id}`, onclick: () => { if (e.hp > 0) { aim = e.id; draw(); } } },
          ready && chosen === e.id && shown.length > 1 ? h('span.aim', {}, 'Target') : null,
          h('b', {}, Foe.name(e)), h('.figure', {}, Art.sprite(e.kind, snug ? 3 : boss ? 6 : 5, Foe.name(e))), bar(e.hp, e.maxHp, 'blood', 'Health'),
          h('.footing', tip(words.Footing), h('span', {}, 'Footing'), Array.from({ length: Math.max(e.maxPoise, e.poise) }, (_, i) => h('i' + (i < e.poise ? '.on' : '')))), chips(e),
          e.hp <= 0 ? h('.next.faint', {}, 'Down') : e.broken ? [h('.next.lamp', {}, 'Off balance'), h('div', {}, 'Loses its next move. Hit it now.')] : [h('.next.' + (attack ? 'blood' : 'steel'), attack ? tip(blowTip) : {}, attack ? `Hits ${n.hits > 1 ? `${blow} × ${n.hits}` : blow}` : n.name),
            h('div.faint', {}, attack ? h('b', {}, `${n.name}. `) : null, n.text), side ? h('.effects', {}, side) : null]);
      });
      const buttons = [{ id: 'strike', level: 1 }, { id: 'guard', level: 1 }, ...run.skills].map(({ id, level }, i) => {
        const s = Skill.find(id), rest = f.waits[id], num = s.isAttack ? (aimed ? run.damage(s, aimed) : run.damageShown(s)) : 0, oil = run.oilCost(s);
        const value = num > 0 ? `${num}${s.hits > 1 ? `×${s.hits}` : ''}` : s.ward[level - 1] > 0 ? `+${s.ward[level - 1]}` : s.burn[level - 1] > 0 ? `${s.burn[level - 1]}` : '';
        const plain = s.isAttack && num > 0 ? run.plainDamage(s, level, aimed) : 0, best = s.trick?.k === 'sharpTiming' ? 2.25 : Timing.hit.perfect;
        const why = rest ? `Ready in ${count(rest, 'turn')}.` : f.effort < s.cost ? 'Not enough effort left this turn.' : run.oil < oil ? 'Not enough oil.' : '';
        return h('div', !ready ? {} : tip(`${skillTip(s, level)}${plain ? `\n\nMissed ring ${whole(plain)}, good ${whole(plain * Timing.hit.good)}, perfect ${whole(plain * best)}${s.hits > 1 ? ' for each hit' : ''}.` : ''}${why ? `\n\n${why}` : ''}`),
          color(h('button.skill', { id: `skill-${id}`, disabled: !ready || !run.canUse(s), onclick: () => use(s) }, h('.row', {}, key(i + 1), skillIcon(s, 1.3), h('b.grow', {}, s.name), h('span.num', {}, value)),
            h('small', {}, h('b' + (rest ? '.steel' : '.cost'), {}, rest ? `Ready in ${count(rest, 'turn')}. ` : `${s.cost === 0 ? 'Free' : `${s.cost} effort`}${oil > 0 ? `, ${oil} oil` : ''}. `), s.text(level))), s.school));
      });
      const items = run.items.some((_, i) => run.canUseItem(i));
      const more = [f.evade > 0 ? h('span', {}, `Next ${count(f.evade, 'hit')} will miss`) : null, f.echo ? h('span.moss', {}, 'Echo: next skill happens twice') : null, f.nextHit > 0 ? h('span.lamp', {}, `Next attack +${f.nextHit}%`) : null, f.stoke > 0 ? h('span', {}, `Stoke +${f.stoke}`) : null];
      root.replaceChildren(h('.arena', {}, h('.stack', {}, h('.foes', {}, cards), h('p.line', { id: 'line', role: 'status' }, line),
        h('.card.you', { id: 'you' }, h('.figure', {}, Art.sprite(hero(run), 2.4, 'You')), h('.grow', {}, h('.row', {}, bar(look.hp, run.maxHp, 'blood', 'You', words.Health), bar(run.oil, run.maxOil, 'lamp', 'Lamp oil', words.Oil)))),
        h('.row', {}, h('b', tip('Effort is what skills cost. It comes back every turn.'), 'Effort'), h('span', { ariaLabel: `${look.effort} effort left` }, Array.from({ length: Math.max(3, f.effort) }, (_, i) => h('i.dot' + (i < f.effort ? '.on' : '')))), h('span.faint', {}, `Turn ${turn}`), h('.grow', {}, chips({ ward: look.ward, burn: f.burn, weak: f.weak, exposed: f.exposed }, more)),
          h('button', { id: 'items', disabled: !ready || !items, onclick: bag }, key('Q'), `Items ${run.items.length}`), h('button.main', { id: 'end-turn', disabled: !ready, onclick: end }, key('Enter'), 'End turn')),
        h('.skills', {}, buttons)), logBox(fightLog, 'What happened')),
        keybar([[range(buttons.length), 'Skill'], ['Tab', 'Next target'], ['Space', 'Ring'], ['Q', 'Item'], ['Enter', 'End turn']]));
      // A boss, two helpers and five wordy skills do not fit a short window, so the pictures give way.
      if (!snug && root.querySelector('.arena > .stack').getBoundingClientRect().bottom + scrollY > document.getElementById('keybar').getBoundingClientRect().top) { snug = true; draw(); }
    }
    redraw = () => { snug = false; draw(); };
    function choose(change, what) {
      if (busy) return;
      busy = true; look = session.run.look; if (what) say(what, 'steel');
      session.act(change); catchUp();
    }
    function use(s) {
      if (busy) return;
      const run = session.run, rest = run.fight.waits[s.id];
      if (run.canUse(s)) { const t = target(); line = `You use ${s.name}.`; choose(r => r.use(s, t), line); return; }
      line = rest ? `${s.name} is ready in ${count(rest, 'turn')}.` : `Not enough ${run.fight.effort < s.cost ? 'effort' : 'oil'} for ${s.name}.`;
      Sfx.play('miss'); draw();
    }
    const end = () => { if (!busy) { line = ''; choose(r => r.endTurn(), 'You end your turn.'); } };
    function bag() {
      if (busy || !session.run.items.some((_, i) => session.run.canUseItem(i))) return;
      const d = dialog('Use an item', (_, close) => session.run.items.map((id, i) => session.run.canUseItem(i) ? choice(i + 1, Item.find(id).name, Item.find(id).text, '', () => { close(); const t = target(); choose(r => r.useItem(i, t), `You use the ${Item.find(id).name}.`); }, null, { id: `item-${i}` }, Art.sprite(id, 2)) : null));
      d.addEventListener('keydown', e => { d.querySelector(`#item-${e.key - 1}`)?.click(); });
    }

    /** Plays back what happened, then asks for the next tap, or hands the turn over, or leaves. */
    async function catchUp() {
      busy = true;
      for (const m of session.takeMoments()) { await showMoment(m); if (!live()) return; }
      const run = session.run, f = run.fight;
      look = run.look; timed = null;
      if (run.stage !== 'fight') {
        const lost = run.stage === 'over' && !run.won;
        line = lost ? 'The lamp goes out.' : 'The way is clear.';
        write(journal, lost ? '' : `Beat ${began.fight.foes.map(Foe.name).join(', ')}.`, 'moss'); compare(began, run);
        draw(); await wait(0.9);
        if (live()) { session.turnPage(); show(); }
        return;
      }
      if (!f.swing && !f.blow) { acting = null; line = 'Your turn. Use your effort, then end the turn.'; busy = false; draw(); return; }
      const isBlock = !!f.blow, ring = session.settings.timing ? run.ring(session.settings.slow) : null;
      // Without timing, and for blows that timing cannot soften, there is nothing to tap.
      if (!ring) {
        const heavy = isBlock && Foe.next(Fight.foe(f, f.blow.foe)).heavy;
        if (heavy) line = 'Too heavy to block! Only Ward helps.';
        draw(); await wait(0.35);
        if (live()) settle('good', isBlock);
        return;
      }
      draw();
      const x = f.swing ?? f.blow, { timing, early } = await tapRing(ring, isBlock, x.of > 1 ? `${x.of - x.left + 1} of ${x.of}` : '');
      if (!live()) return;
      timed = timing === 'miss' ? (early ? 'too early' : 'too late') : timing;
      fly(isBlock ? you : foeBox(f.swing.target !== null && Fight.foe(f, f.swing.target)?.hp > 0 ? f.swing.target : target()), { miss: early ? 'Too early' : 'Too late', good: isBlock ? 'Good block' : 'Good hit', perfect: isBlock ? 'Perfect block!' : 'Perfect hit!' }[timing], { miss: 'faint', good: '', perfect: 'lamp' }[timing], timing === 'perfect');
      Sfx.play(timing === 'miss' ? 'miss' : timing === 'perfect' ? 'perfect' : isBlock ? 'block' : 'hit');
      settle(timing, isBlock);
    }
    function settle(timing, isBlock) { session.act(r => { if (isBlock) r.block(timing); else r.land(timing); }); catchUp(); }

    async function showMoment({ beat: b, look: l }) {
      const one = id => l.foes.find(e => e.id === id), name = id => Foe.name(one(id)), how = timed ? ` (${timed})` : '';
      let pause = 0.4, moved = null;
      look = l;
      switch (b.k) {
        case 'foeHurt': fly(foeBox(b.id), `−${b.n}`, b.timing === 'perfect' ? 'lamp' : '', true); say(`${name(b.id)} takes ${b.n}${b.timing ? how : ''}.`, b.timing === 'perfect' ? 'lamp' : ''); if (!timed) Sfx.play('hit'); moved = [foeBox(b.id) + ' .figure', 'hit']; pause = 0.32; break;
        case 'foeBurned': fly(foeBox(b.id), `Burn −${b.n}`, 'lamp', true); line = `${name(b.id)} burns.`; say(`${name(b.id)} burns for ${b.n}.`, 'lamp'); Sfx.play('burn'); moved = [foeBox(b.id) + ' .figure', 'hit']; break;
        case 'foeShielded': fly(foeBox(b.id), 'Ward', 'steel'); say(acting === b.id ? `${name(b.id)} gains Ward.` : `${name(b.id)}'s Ward takes the hit.`); Sfx.play('ward'); break;
        case 'foeDown': one(b.id).fell = true; line = `${name(b.id)} goes down.`; say(line, 'moss'); Sfx.play('down'); pause = 0.55; break;
        case 'foeBroken': fly(foeBox(b.id), 'Footing broken!', 'lamp', true); line = `${name(b.id)} loses its footing and its next move.`; say(line, 'lamp'); Sfx.play('break'); pause = 0.75; break;
        case 'foeUp': acting = b.id; line = `${name(b.id)} finds its feet.`; say(line); pause = 0.7; break;
        case 'foeActs': { acting = b.id; timed = null; const n = Foe.next(one(b.id)); line = `${name(b.id)}: ${n.name}`; say(`${line}.${n.kind === 'attack' ? '' : ' ' + effects(n) + '.'}`); moved = [foeBox(b.id) + ' .figure', 'lunge']; pause = n.kind === 'attack' ? 0.6 : 0.9; break; }
        case 'foeAngry': fly(foeBox(b.id), 'Angry!', 'blood', true); line = `${name(b.id)} changes its habits.`; say(line, 'blood'); Sfx.play('break'); pause = 1.1; break;
        case 'joined': line = `${name(b.id)} joins in.`; say(line, 'blood'); Sfx.play('door'); pause = 0.8; break;
        case 'hurt': fly(you, `−${b.n}`, 'blood', true); say(`You take ${b.n}${how}.`, 'blood'); Sfx.play('hurt'); moved = [you, 'hit']; hurtGlow.animate([{ opacity: 0.75 }, { opacity: 0 }], { duration: 450 / fast }); pause = 0.45; break;
        case 'burned': fly(you, `Burn −${b.n}`, 'blood', true); line = 'You are burning.'; say(`You burn for ${b.n}.`, 'blood'); Sfx.play('burn'); pause = 0.6; break;
        case 'warded': fly(you, `+${b.n} Ward`, 'steel'); say(`You gain ${b.n} Ward.`); Sfx.play('ward'); pause = 0.3; break;
        case 'blocked': fly(you, 'Ward held', 'steel', true); say(`Your Ward takes all of it${how}.`, 'moss'); Sfx.play('block'); break;
        case 'evaded': fly(you, 'It misses you', 'moss', true); say('The blow misses you.', 'moss'); pause = 0.5; break;
        case 'healed': fly(you, `+${b.n} health`, 'moss'); say(`You heal ${b.n}.`, 'moss'); Sfx.play('heal'); break;
        case 'oil': fly(you, b.n > 0 ? `+${b.n} oil` : `−${-b.n} oil`, 'lamp'); say(b.n > 0 ? `You gain ${b.n} oil.` : `You lose ${-b.n} oil.`, 'lamp'); pause = 0.25; break;
        case 'effort': fly(you, `+${b.n} effort`, 'lamp'); say(`You gain ${b.n} effort.`, 'lamp'); pause = 0.3; break;
        case 'saved': line = 'Not yet. You get back up.'; say(line, 'moss'); Sfx.play('heal'); pause = 1.2; break;
        case 'yourTurn': acting = null; turn += 1; timed = null; say(`Turn ${turn}`, 'turn'); pause = 0.15; break;
      }
      draw(); if (moved) jolt(...moved);
      await wait(pause);
    }
    keys = (k, e) => {
      if (document.getElementById('ring')) { if ((k === ' ' || k === 'Enter') && !e.repeat) window.dispatchEvent(new CustomEvent('ring-tap', { detail: e.timeStamp })); return true; }
      if (e.repeat) return true;
      const s = [{ id: 'strike' }, { id: 'guard' }, ...session.run.skills][k - 1];
      if (s) use(Skill.find(s.id));
      else if (k === 'Enter') end();
      else if (k === 'q') bag();
      else if (k === 'Tab' || k === 'ArrowRight' || k === 'ArrowLeft') {
        const up = Fight.standing(session.run.fight), i = up.findIndex(x => x.id === target()), by = k === 'ArrowLeft' || e.shiftKey ? up.length - 1 : 1;
        if (up.length) aim = up[(i + by) % up.length].id;
        if (!busy) draw();
      } else return k === ' ';
      return true;
    };
    line = session.run.fight.turn <= 1 ? Fight.standing(session.run.fight).map(Foe.name).join(', ') : 'Where you left off.';
    say(`Turn ${turn}`, 'turn');
    draw();
    wait(0.5).then(() => { if (live()) catchUp(); });
  }

  /** The closing ring. The whole window takes the click, so the eye can stay on the ring. It waits while the player is looking elsewhere. */
  function tapRing(ring, isBlock, label) {
    return new Promise(done => {
      const tone = isBlock ? '#78bde6' : '#ffc752', size = 350, says = isBlock ? 'Press Space or click on the white line to block' : 'Press Space or click on the white line to hit harder';
      const canvas = h('canvas', { width: size * 2, height: size * 2 }), words = h('p', {}, says), veil = h('div', { id: 'ring', role: 'button', ariaLabel: says }, canvas, words);
      const g = canvas.getContext('2d'); g.scale(2, 2); g.textAlign = 'center';
      const circle = (r, width, style, alpha = 1) => { g.globalAlpha = alpha; g.lineWidth = width; g.strokeStyle = style; g.beginPath(); g.arc(size / 2, size / 2, Math.max(0, r), 0, 7); g.stroke(); g.globalAlpha = 1; };
      let over = false, start = 0, late = 0, paused = false;
      const away = () => document.hidden || !document.hasFocus() || !!document.querySelector('dialog[open]');
      const finish = seconds => {
        if (over) return; over = true; clearTimeout(late);
        window.removeEventListener('ring-tap', tap); window.removeEventListener('blur', pause); document.removeEventListener('visibilitychange', look);
        veil.remove(); done({ timing: seconds === null ? 'miss' : ring.judge(seconds), early: seconds !== null && seconds < ring.seconds });
      };
      /** Begins the ring from its widest, `lead` milliseconds from now. */
      const begin = lead => { paused = false; words.className = ''; words.textContent = says; start = performance.now() + lead; clearTimeout(late); late = setTimeout(() => finish(null), lead + ring.end * 1000); requestAnimationFrame(frame); };
      function pause() { if (over || paused) return; paused = true; clearTimeout(late); words.className = 'paused'; words.textContent = 'Paused. Press Space or click to start this ring again.'; paint(1); }
      const look = () => { if (document.hidden) pause(); };
      const press = at => { if (paused) begin(600); else finish((at - start) / 1000); };
      const tap = e => press(e.detail || performance.now());
      window.addEventListener('ring-tap', tap); window.addEventListener('blur', pause); document.addEventListener('visibilitychange', look);
      veil.addEventListener('pointerdown', e => press(e.timeStamp));
      function paint(left) {
        g.clearRect(0, 0, size, size);
        // The band to land in, and the mark at its heart.
        circle(64, 210 * ring.good / ring.seconds, tone, 0.3); circle(64, 4, '#f5eddb'); circle(64 + 105 * left, 7, tone);
        g.fillStyle = '#f5eddb'; g.font = '700 30px "Segoe UI", sans-serif'; g.fillText(isBlock ? 'Block' : 'Hit', size / 2, size / 2 + (label ? 2 : 10));
        if (label) { g.font = '18px "Segoe UI", sans-serif'; g.fillText(label, size / 2, size / 2 + 26); }
      }
      function frame() { if (over || paused) return; paint(Math.min(1, 1 - (performance.now() - start) / 1000 / ring.seconds)); requestAnimationFrame(frame); }
      document.body.append(veil);
      if (away()) pause(); else begin(100);
    });
  }

  // The end
  function over() {
    const run = session.run, pay = session.payout, t = run.tally, home = () => { session.leave(); show(); };
    const by = Villain.all.find(v => run.ending.endsWith(v.name));
    Sfx.play(run.won ? 'victory' : 'death');
    root.replaceChildren(h('.stack.narrow', {}, scene(run.won ? [['lit', 0], ['lit', 1.1], ['lit', 2.2], ['lit', 3.3], [hero(run), 4.4], ['lit', 5.6], ['lit', 6.7], ['lit', 7.8], ['lit', 8.9], ['lit', 10]] : [['lamp', 1.5], [hero(run), 4], ...(by ? [[by.id, 6]] : [])], run.won),
      h('h1.' + (run.won ? 'lamp' : 'blood'), { id: 'ending', style: 'text-align:center' }, run.won ? 'The ninth lamp is lit' : 'The lamp went out'),
      h('p', { style: 'text-align:center' }, run.won ? 'Far above, a street you know turns gold, and someone at a window wonders who remembered.' : `Floor ${run.floorNumber}, ${Region.floorName(run.floorNumber)}. Ended by: ${run.ending}.`),
      pay ? [h('.card', { style: 'text-align:center' }, h('h1.lamp', { id: 'payout' }, count(pay.embers, 'ember')), h('p.faint', {}, `Yours to keep. You have ${session.profile.embers} to spend at the Guild.`)), pay.feats.map(id => Feat.all.find(f => f.id === id)).map(f => plate(f.name, f.text, `+${f.embers}`, 'lamp')), pay.newDepth ? h('b', {}, `Depth ${session.profile.deepest} is open.`) : null] : null,
      h('.facts', {}, [['Villains beaten', t.kills], ['Lamps lit', t.lamps], ['Perfect hits', t.perfectHits], ['Perfect blocks', t.perfectBlocks], ['Hardest hit', t.bestHit], ['Checks passed', t.checksPassed]].map(([a, b]) => h('.card', {}, h('span.faint', {}, a), h('b', {}, b)))),
      h('button.main.big', { id: 'to-guild', onclick: home }, key('Enter'), 'To the Guild')), keybar([['Enter', 'To the Guild']]));
    keys = (k, e) => { if (k === 'Enter' && !e.repeat) { home(); return true; } return false; };
  }

  Sfx.set(!!session.settings.sound, session.settings.volume ?? 0.5);
  U.session = session;
  show();
})(globalThis.Undercroft);
