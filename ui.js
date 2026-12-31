// The screens: Guild, map, check, fight, reward and the end. All rules live in rules/.
(function (U) {
  'use strict';
  const { Session, Store, MemoryBox, Floor, Point, Mark, Region, Villain, Skill, Relic, Item, Check, CheckState, Reward, Kit, Upgrade, Feat, Depth, School, Ability, Run, Fight, Foe, count } = U;
  const params = new URLSearchParams(location.search);
  // ?seed=11 starts every run from that seed. ?fast=20 plays the pauses 20 times faster, for tests; rings keep their real speed.
  const fast = Math.max(1, Number(params.get('fast')) || 1);
  let box, canSave = true;
  try { box = window.localStorage; box.setItem('undercroft-try', '1'); box.removeItem('undercroft-try'); } catch { box = new MemoryBox(); canSave = false; }
  const session = new Session(new Store(box));
  const root = document.getElementById('page');
  /** What the current screen does with a key. Returns true if it used it. */
  let keys = () => false;
  /** Bumped whenever the screen changes, so a pause that ends late does nothing. */
  let screen = 0;
  const wait = s => new Promise(done => setTimeout(done, s * 1000 / fast));

  /** Builds an element. Text always goes in as text, never as HTML. */
  function h(tag, props = {}, ...kids) {
    const [name, ...classes] = tag.split('.'), e = document.createElement(name || 'div');
    if (classes.length) e.className = classes.join(' ');
    for (const [k, v] of Object.entries(props)) { if (v === undefined || v === null || v === false) continue; if (k in e && k !== 'list') e[k] = v; else e.setAttribute(k, v); }
    e.append(...kids.flat(3).filter(x => x !== null && x !== undefined && x !== false && x !== ''));
    return e;
  }
  const key = k => h('kbd', {}, k);
  const color = (el, c) => { if (c) el.style.borderColor = `var(--${c})`; return el; };
  function bar(value, full, tone, label) {
    const fill = h('i'); fill.style.width = `${Math.max(0, Math.min(100, 100 * value / full))}%`; fill.style.background = `var(--${tone})`;
    return h('.bar', { role: 'img', ariaLabel: `${label} ${value} of ${full}` }, fill, h('b', {}, `${label} ${value}/${full}`));
  }
  const vitals = run => h('.row', {}, bar(run.hp, run.maxHp, 'blood', 'Health'), bar(run.oil, run.maxOil, 'lamp', 'Lamp oil'));
  function choice(hint, name, text, tag, onclick, tone, extra = {}) {
    return color(h('button.pick', { onclick, ...extra }, hint ? key(hint) : null, h('span.grow', {}, h('b', {}, name), h('div.text', {}, text)), tag ? h('span.tag', {}, tag) : null), tone);
  }
  const plate = (name, text, tag, tone, extra) => color(h('.card.row', {}, h('.grow', {}, h('b', {}, name), h('.faint', {}, text)), tag ? h('span.faint', {}, tag) : null, extra), tone);
  const costText = s => `Costs ${s.cost} effort${s.oil > 0 ? ` and ${s.oil} oil` : ''}${s.wait > 1 ? `, then rests ${count(s.wait - 1, 'turn')}` : s.wait === 1 ? ', once a turn' : ''}.`;

  function dialog(title, build) {
    const d = h('dialog'), close = () => d.close();
    const fill = () => d.replaceChildren(h('.stack', {}, h('.row', {}, h('h1.grow', {}, title), h('button', { onclick: close }, key('Esc'), 'Close')), build(fill, close)));
    // The browser hands focus back to the button that opened it, where Enter would open it again.
    d.onclose = () => { d.remove(); document.activeElement?.blur(); };
    fill(); document.body.append(d); d.showModal();
    return d;
  }
  const ask = (title, text, yes, act) => dialog(title, (_, close) => [h('p', {}, text), h('.row', {}, h('button.danger', { onclick: () => { close(); act(); } }, yes), h('button', { onclick: close }, 'Never mind'))]);

  const pages = { guild, map, fight, check, reward, over };
  function show() { screen += 1; keys = () => false; pages[session.page](); window.scrollTo(0, 0); }
  const act = change => { session.act(change); show(); };

  document.addEventListener('keydown', e => {
    if (document.querySelector('dialog[open]') || e.ctrlKey || e.altKey || e.metaKey || /^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName)) return;
    // Enter and Space on a focused button press that button, unless a ring is waiting for the tap.
    if ((e.key === 'Enter' || e.key === ' ') && e.target.tagName === 'BUTTON' && !document.getElementById('ring')) return;
    if (keys(e.key.length === 1 ? e.key.toLowerCase() : e.key, e)) e.preventDefault();
  });

  // Guild
  let shelf = 'Training';
  function guild() {
    const p = session.profile, underway = session.isUnderway, n = session.run?.floorNumber;
    const start = () => { session.begin(params.has('seed') ? Number(params.get('seed')) : undefined); show(); };
    const goOn = () => { session.turnPage(); show(); };
    const primary = underway ? goOn : start;
    const goods = Upgrade.all.filter(u => ({ training: 'Training', kit: 'Training', skill: 'Skills', relic: 'Relics' })[u.kind.k] === shelf);
    const wares = shelf === 'Feats'
      ? Feat.all.map(f => plate(f.name, f.text, p.feats.includes(f.id) ? 'Done' : `${f.embers} embers`, p.feats.includes(f.id) ? 'moss' : null))
      : goods.map(u => {
        const price = p.price(u), school = u.kind.k === 'skill' ? Skill.find(u.kind.v).school : null;
        return plate(u.name, u.text, school ? School.name(school) : u.prices.length > 1 ? `${p.rank(u.id)} of ${u.prices.length}` : '', price === null ? 'moss' : school,
          price === null ? h('b.moss', {}, 'Yours') : h('button.main', { id: 'buy-' + u.id, disabled: !p.canBuy(u), ariaLabel: `Buy ${u.name} for ${price} embers`, onclick: () => { const y = scrollY; session.buy(u); show(); scrollTo(0, y); } }, `Buy ${price}`));
      });
    root.replaceChildren(h('.stack', {},
      h('.row', {}, h('h1.grow', {}, 'Undercroft'), h('button', { onclick: help }, key('H'), 'How to play'), h('button', { onclick: settings }, 'Settings'), h('button', { onclick: saves }, 'Save file')),
      session.notice ? h('p.lamp', { id: 'notice' }, session.notice) : null,
      canSave ? null : h('p.blood', {}, 'This browser is not letting the page save. Progress will be lost when the tab closes.'),
      h('p.faint', {}, p.runs === 0 ? 'Nine floors down, nine lamps gone out. Go and light them.' : `${count(p.runs, 'run')}, ${count(p.wins, 'win')}. Deepest floor: ${p.bestFloor}.`),
      h('.row', {}, h('button.main', { id: 'begin', onclick: primary }, key('Enter'), underway ? `Go on, floor ${n}` : 'Go down'),
        underway ? h('button', { onclick: () => ask('Start over?', 'The run you are on ends without paying its embers.', 'Start a new run', start) }, 'New run') : null),
      h('h2', {}, 'Begin with'),
      h('.shop', {}, Kit.all.filter(k => p.has(k.id)).map(k => choice(null, k.name, `${k.text} ${School.line(k.id)}`, p.kit === k.id ? 'Chosen' : '', () => { session.pickKit(k.id); show(); }, p.kit === k.id ? 'lamp' : null))),
      p.deepest > 0 ? [h('.row', {}, h('h2', {}, `Depth ${p.depth}`), h('button', { ariaLabel: 'Shallower', disabled: p.depth <= 0, onclick: () => { session.pickDepth(p.depth - 1); show(); } }, '−'), h('button', { ariaLabel: 'Deeper', disabled: p.depth >= p.deepest, onclick: () => { session.pickDepth(p.depth + 1); show(); } }, '+')),
        h('p.faint', {}, p.depth === 0 ? 'The usual dangers.' : `${Depth.rules.slice(0, p.depth).join(' ')} Embers are worth ${15 * p.depth}% more.`)] : null,
      h('.row', {}, h('h2.grow', {}, 'The Guild'), h('b.lamp', { id: 'embers' }, `${p.embers} embers to spend`)),
      h('p.faint', {}, 'Every run pays embers, however it ends. What you buy here is yours for good.'),
      h('.row', {}, ['Training', 'Skills', 'Relics', 'Feats'].map(s => color(h('button', { onclick: () => { const y = scrollY; shelf = s; show(); scrollTo(0, y); } }, s), s === shelf ? 'lamp' : null))),
      h('.shop', {}, wares)));
    keys = k => { if (k === 'Enter') primary(); else if (k === 'h') help(); else return false; return true; };
    if (!session.settings.seenHelp) { session.set({ seenHelp: true }); help(); }
  }
  function help() {
    dialog('How to play', () => [
      ['Explore', 'Move with the arrow keys, WASD, or by clicking a tile. E walks on to somewhere new. Each step burns 1 oil. Find the stairs. The lamp on each floor gives oil and a rest, or practice.'],
      ['Checks', 'Pick a way. The odds and both results are shown before you roll.'],
      ['Fight', 'You have 3 effort a turn. Every villain shows what it does next and how hard it hits. Number keys use skills, Tab changes your target, Enter ends the turn.'],
      ['Timing', 'Press Space or click as the ring closes on the line. Good timing hits harder, and softens a blow you block.'],
      ['Footing', "The small bars under a villain's health. Knock them all out and it loses its next move and takes half again."],
      ['Words to know', 'Burn hurts at the start of a turn and fades by 1. Weak deals a quarter less. Exposed takes half again. Ward soaks up damage until your next turn.'],
      ['Embers', 'However a run ends, it pays embers. Spend them at the Guild on things you keep.'],
    ].map(([a, b]) => plate(a, b)));
  }
  function settings() {
    dialog('Settings', (fill, close) => {
      const s = session.settings, tick = (id, label, on, disabled) => h('label.row', {}, h('input', { type: 'checkbox', id, checked: on, disabled, onchange: e => { session.set({ [id]: e.target.checked }); fill(); } }), label);
      return [tick('timing', 'Timing rings', s.timing, false), tick('slow', 'Slower rings', s.slow, !s.timing),
        h('p.faint', {}, 'With rings off, every hit and block counts as a good one, so only your choices matter.'),
        h('button.danger', { onclick: () => { close(); ask('Erase everything?', 'Ends the current run and gives up every ember, feat and purchase. This cannot be undone.', 'Erase everything', () => { session.eraseEverything(); show(); }); } }, 'Erase everything')];
    });
  }
  function saves() {
    dialog('Save file', (_, close) => {
      const said = h('p.lamp', { role: 'status' });
      return [h('p', {}, 'Progress is kept in this browser. Export a copy to keep it safe or to move it to another browser.'),
        h('button.main', { id: 'export', onclick: () => {
          const url = URL.createObjectURL(new Blob([session.exportText()], { type: 'application/json' }));
          h('a', { href: url, download: 'undercroft-save.json' }).click(); setTimeout(() => URL.revokeObjectURL(url), 10000);
          said.textContent = 'Saved as undercroft-save.json in your downloads.';
        } }, 'Export'),
        h('label.stack', {}, 'Import a save file. This replaces what is here now.', h('input', { type: 'file', id: 'import', accept: '.json,application/json', onchange: async e => {
          const file = e.target.files[0]; if (!file) return;
          if (session.importText(await file.text())) { close(); session.notice = 'Save file imported.'; show(); } else said.textContent = 'That is not an Undercroft save file. Nothing was changed.';
        } })), said];
    });
  }

  // Map
  const glyphs = { check: '?', item: '✚', chest: '■', lamp: '♨', stairs: '▼' };
  function map() {
    const here = screen, board = h('.board', { id: 'board' }), side = h('.stack');
    root.replaceChildren(h('.map', {}, board, side));
    /** A villain that was picked out. Walking into a fight always takes a second press. */
    let facing = null, walk = null, leaving = false;
    const foeAt = p => session.run.floor.visibleMarks.find(m => Point.same(m.at, p) && Mark.isFoe(m));

    function draw() {
      const run = session.run, f = run.floor, marks = f.visibleMarks, tiles = [];
      for (let y = 0; y < Floor.height; y++) for (let x = 0; x < Floor.width; x++) {
        const p = Point(x, y), seen = f.isSeen(p), open = f.isOpen(p), m = marks.find(m => Point.same(m.at, p));
        const lit = Point.steps(p, run.at) <= 3 && !run.isDark;
        const t = h('.tile' + (!seen ? '' : open ? '.floor' + (lit ? '' : '.far') : '.wall'), { onclick: () => tap(p) });
        if (m) {
          const boss = m.kind.k === 'foes' && Villain.find(m.kind.ids[0]).isBoss;
          t.title = Mark.name(m);
          t.append(h(`.m.${m.kind.k}${m.kind.elite || boss ? '.hard' : ''}`, {}, m.kind.k === 'foes' ? Villain.find(m.kind.ids[0]).name.replace(/^(The|Old) /, '')[0] : glyphs[m.kind.k]));
          if (m.kind.k === 'foes' && m.kind.ids.length > 1) t.append(h('sup', {}, m.kind.ids.length));
        }
        if (facing && Point.same(facing.at, p)) t.style.boxShadow = 'inset 0 0 0 4px var(--lamp)';
        if (Point.same(p, run.at)) t.append(h('.hero' + (run.isDark ? '.dark' : ''), { title: 'You' }));
        tiles.push(t);
      }
      board.replaceChildren(...tiles);
      const way = f.wayOn(run.at), block = inTheWay(), toStairs = f.isSeen(f.stairs) && f.path(run.at, f.stairs);
      side.replaceChildren(...[
        h('.row', {}, h('.grow', {}, h('b.lamp', {}, `Floor ${run.floorNumber}`), h('h1', {}, Region.floorName(run.floorNumber))), h('b.lamp', {}, `${run.embers} embers`)),
        vitals(run),
        facing ? h('.card.stack', { id: 'facing' }, h('b', {}, Mark.name(facing)), h('p.faint', {}, threat(facing)), h('button.danger', { id: 'fight', onclick: fightIt }, key('Enter'), 'Fight'))
          : h('p.note' + (run.note ? '' : '.faint'), { id: 'note' }, run.note || (block ? 'Something stands between you and the rest of this floor.' : 'Move with the arrow keys or WASD, or click a tile. Each step burns 1 oil.')),
        run.canDescend ? h('button.main', { id: 'descend', onclick: descend }, key('G'), 'Go down the stairs') : null,
        h('.row', {},
          way ? h('button', { id: 'explore', onclick: explore }, key('E'), 'Explore') : block && !facing ? h('button', { onclick: explore }, key('E'), 'Face it') : null,
          !run.canDescend && toStairs ? h('button', { id: 'stairs', onclick: stairs }, key('T'), 'Walk to the stairs') : null,
          h('button', { id: 'pack', onclick: pack }, key('P'), `Pack ${run.items.length}/${run.pocket}`),
          h('button', { onclick: leave }, key('Esc'), 'Guild')),
        h('div', {}, h('b', {}, 'Skills: '), run.skills.map(s => `${Skill.find(s.id).name} ${s.level}`).join(', ') || 'none'),
        h('div', {}, h('b', {}, 'Relics: '), run.relics.map(id => Relic.find(id).name).join(', ') || 'none yet'),
        h('.legend.faint', {}, h('span', {}, 'Red circle: villains'), h('span', {}, 'Gold rim: hardened, or a boss'), h('span', {}, '? Something odd'), h('span', {}, '✚ Item'), h('span', {}, '■ Guild chest'), h('span', {}, '♨ Unlit lamp'), h('span', {}, '▼ Stairs down'))].filter(Boolean));
    }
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
        session.act(run => { stop = run.step(p); });
        draw();
        if (session.run.stage !== 'map') { leaving = true; walk = null; await wait(0.45); if (here === screen) { session.turnPage(); show(); } return; }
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
    function descend() { if (!walk && !leaving && session.run.canDescend) { session.act(r => r.descend()); show(); } }
    function leave() { if (!leaving) { walk = null; session.leave(); show(); } }
    function pack() {
      if (walk || leaving) return;
      dialog('Your pack', (fill, close) => {
        const run = session.run;
        return [h('h2', {}, `Items, ${run.items.length} of ${run.pocket}`), run.items.length ? null : h('p.faint', {}, 'Nothing in your pocket yet.'),
          run.items.map((id, i) => plate(Item.find(id).name, Item.find(id).text, '', null, run.canUseItem(i) ? h('button.main', { onclick: () => { session.act(r => r.useOnMap(i)); draw(); fill(); } }, 'Use') : null)),
          h('h2', {}, `Skills, ${run.skills.length} of ${Run.slots}`), run.skills.map(s => plate(Skill.find(s.id).name, `${Skill.find(s.id).text(s.level)} ${costText(Skill.find(s.id))}`, `Level ${s.level}`, Skill.find(s.id).school)),
          h('h2', {}, `Relics, ${run.relics.length}`), run.relics.length ? run.relics.map(id => plate(Relic.find(id).name, Relic.find(id).text)) : h('p.faint', {}, 'Hardened villains, bosses and some chests give relics.'),
          h('h2', {}, 'In checks'), h('p', {}, Ability.allCases.map(a => `${Ability.name(a)} +${run.abilities[a]}`).join('   ')),
          h('button.danger', { onclick: () => { close(); ask('Give up this run?', 'You keep the embers you earned.', 'Give up', () => { session.act(r => r.giveUp()); session.turnPage(); show(); }); } }, 'Give up this run')];
      });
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
    const head = [vitals(run), h('h1', {}, c.title), h('p', {}, c.text)];
    const put = (...kids) => root.replaceChildren(h('.stack.narrow', {}, head, kids));
    function choices() {
      put(h('button', { id: 'closer', disabled: run.oil < Run.lampOil, ariaPressed: String(close), onclick: toggle }, key('L'), h('b', {}, `Hold the lamp closer: ${close ? 'yes' : 'no'}`), h('span.faint', {}, `  ${Run.lampOil} oil for +${Run.lampBonus} on the die`)),
        c.ways.map((way, i) => {
          const odds = Math.round(run.odds(way, close) * 100);
          return color(h('button.pick', { id: `way-${i}`, disabled: !run.canTry(way, close), onclick: () => attempt(i) }, key(i + 1),
            h('span.grow', {}, h('b', {}, way.label), way.oil > 0 ? h('div.lamp', {}, `Costs ${way.oil} oil`) : null,
              h(way.bad ? 'div.moss' : 'div.faint', {}, (way.bad ? 'If it works: ' : '') + way.good.summary), way.bad ? h('div.blood', {}, 'If not: ' + way.bad.summary) : null),
            way.ability ? h('span', {}, h('b.' + (odds >= 60 ? 'moss' : odds >= 40 ? 'lamp' : 'blood'), {}, `${odds}%`), h('div.faint', {}, `${Ability.name(way.ability)} +${run.bonus(way, close)}`)) : null));
        }));
      keys = (k, e) => { if (e.repeat) return true; if (k === 'l') toggle(); else if (c.ways[k - 1]) attempt(k - 1); else return false; return true; };
    }
    function toggle() { if (run.oil >= Run.lampOil) { close = !close; choices(); } }
    async function attempt(i) {
      if (!run.canTry(c.ways[i], close)) return;
      session.act(r => r.attempt(i, close));
      const { check: { result } } = session.run;
      head[0] = vitals(session.run);
      if (result.die !== null) {
        keys = () => true;
        const die = h('.die');
        put(h('b.lamp', {}, c.ways[i].label), h('.row', {}, die, h('h1', {}, 'Rolling')));
        for (let n = 0; n < 10; n++) { die.textContent = 1 + Math.floor(Math.random() * 20); await wait(0.05 + n * 0.012); if (here !== screen) return; }
      }
      settled();
    }
    function settled() {
      const state = session.run.check, r = state.result, way = c.ways[r.way], outcome = CheckState.outcome(state), tone = r.passed ? 'moss' : 'blood';
      const die = h('.die', {}, r.die); die.style.background = `var(--${tone})`;
      const on = () => act(x => x.finishCheck());
      put(h('b.lamp', {}, way.label), r.die === null ? null : h('.row', {}, die, h('div', {}, h('h1', {}, r.passed ? 'It works' : 'It does not work'), h('span.faint', {}, `${r.die} + ${r.bonus} = ${r.die + r.bonus}, needed ${way.target}`))),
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
    const row = (hint, [name, text, tag, tone], onclick, id) => choice(hint, name, text, tag, onclick, tone, { id });
    const pick = o => { if (run.needsRoom(o)) { squeezing = o; draw(); } else act(x => x.take(o)); };
    const swap = i => act(x => x.take(squeezing, i));
    const skip = () => act(x => x.skip()), reroll = () => act(x => x.reroll()), back = () => { squeezing = null; draw(); };
    const canReroll = run.rerolls > 0 && Reward.canReroll(r);
    function draw() {
      let list;
      if (!squeezing) {
        list = r.offers.map(o => () => pick(o));
        root.replaceChildren(h('.stack.narrow', {}, vitals(run), h('h1', {}, Reward.title(r)), h('p.faint', {}, line), r.offers.map((o, i) => row(i + 1, describe(o), list[i], `offer-${i}`)),
          h('.row', {}, h('button', { id: 'skip', onclick: skip }, key('0'), 'Take nothing'), canReroll ? h('button', { onclick: reroll }, key('R'), `Look again (${run.rerolls})`) : null)));
      } else {
        const skill = squeezing.k === 'skill', held = skill ? run.skills : run.items;
        list = held.map((_, i) => () => swap(i));
        const [name, text, tag, tone] = describe(squeezing);
        root.replaceChildren(h('.stack.narrow', {}, h('h1', {}, skill ? 'Forget which skill?' : 'Leave which item?'), h('p.faint', {}, 'To make room for:'), plate(name, text, tag, tone),
          held.map((x, i) => row(i + 1, skill ? [Skill.find(x.id).name, Skill.find(x.id).text(x.level), `Level ${x.level}`, Skill.find(x.id).school] : [Item.find(x).name, Item.find(x).text], list[i], `leave-${i}`)),
          h('button', { onclick: back }, key('0'), 'Back')));
      }
      keys = (k, e) => {
        if (e.repeat) return true;
        if (list[k - 1]) list[k - 1](); else if (k === '0' || k === 'Escape') squeezing ? back() : skip(); else if (k === 'r' && canReroll && !squeezing) reroll(); else return false;
        return true;
      };
    }
    draw();
  }

  // Fights, shown one thing at a time. The rules are always ahead; this catches up at a pace the eye can follow.
  function fight() {
    const here = screen, live = () => here === screen;
    let look = session.run.look, line = '', acting = null, aim = null, busy = true, pops = [];
    const target = () => { const up = Fight.standing(session.run.fight); return up.some(e => e.id === aim) ? aim : up[0]?.id ?? null; };
    const chips = (x, extra = []) => h('.chips', {}, x.ward > 0 ? h('span.steel', {}, `Ward ${x.ward}`) : null, x.burn > 0 ? h('span', { style: 'color:var(--flame)' }, `Burn ${x.burn}`) : null, x.weak > 0 ? h('span.steel', {}, `Weak ${x.weak}`) : null, x.exposed > 0 ? h('span.blood', {}, `Exposed ${x.exposed}`) : null, extra);
    const popsFor = id => h('.pops', {}, pops.filter(p => p.foe === id).map(p => h('div.' + p.tone, {}, p.text)));

    function draw() {
      const run = session.run, f = run.fight, chosen = target(), aimed = Fight.foe(f, chosen), ready = !busy && run.stage === 'fight';
      const cards = look.foes.filter(e => e.hp > 0 || acting === e.id || pops.some(p => p.foe === e.id)).map(e => {
        const n = Foe.next(e), blow = run.incoming(e);
        return h(`.card.foe${ready && chosen === e.id ? '.aimed' : ''}${acting === e.id ? '.acting' : ''}${e.hp > 0 ? '' : '.down'}`, { id: `foe-${e.id}`, onclick: () => { if (e.hp > 0) { aim = e.id; draw(); } } },
          h('b', {}, Foe.name(e)), bar(e.hp, e.maxHp, 'blood', 'Health'), h('.footing', { title: `Footing ${e.poise}` }, Array.from({ length: Math.max(e.maxPoise, e.poise) }, (_, i) => h('i' + (i < e.poise ? '.on' : '')))), chips(e),
          e.broken ? [h('.next.lamp', {}, 'Off balance'), h('div.faint', {}, 'Loses its next move')] : [h('.next.' + (n.kind === 'attack' ? 'blood' : 'steel'), {}, n.kind === 'attack' ? `Hits ${n.hits > 1 ? `${blow} × ${n.hits}` : blow}` : n.name),
            h('div', {}, n.kind === 'attack' ? h('b', {}, n.name) : null), h('div.faint', {}, n.text), n.heavy ? h('b.lamp', {}, "Can't be blocked") : null],
          popsFor(e.id));
      });
      const buttons = [{ id: 'strike', level: 1 }, { id: 'guard', level: 1 }, ...run.skills].map(({ id, level }, i) => {
        const s = Skill.find(id), rest = f.waits[id], num = s.isAttack ? (aimed ? run.damage(s, aimed) : run.damageShown(s)) : 0, oil = run.oilCost(s);
        const value = num > 0 ? `${num}${s.hits > 1 ? `×${s.hits}` : ''}` : s.ward[level - 1] > 0 ? `+${s.ward[level - 1]}` : s.burn[level - 1] > 0 ? `${s.burn[level - 1]}` : '';
        return color(h('button.skill', { id: `skill-${id}`, disabled: !ready || !run.canUse(s), onclick: () => use(s) }, h('.row', {}, key(i + 1), h('b.grow', {}, s.name), h('span.num', {}, value)),
          h('small', {}, s.text(level)), h('small', {}, rest ? `Ready in ${rest}` : `${s.cost === 0 ? 'Free' : `${s.cost} effort`}${oil > 0 ? ` and ${oil} oil` : ''}`)), s.school);
      });
      const items = run.items.some((_, i) => run.canUseItem(i));
      const you = [f.evade > 0 ? h('span', {}, `Next ${count(f.evade, 'hit')} will miss`) : null, f.echo ? h('span.moss', {}, 'Echo') : null, f.nextHit > 0 ? h('span.lamp', {}, `Next attack +${f.nextHit}%`) : null, f.stoke > 0 ? h('span', {}, `Stoke +${f.stoke}`) : null];
      root.replaceChildren(h('.stack', {}, h('.foes', {}, cards), h('p.line', { id: 'line', role: 'status' }, line),
        h('.card', { style: 'position:relative' }, h('.row', {}, bar(look.hp, run.maxHp, 'blood', 'You'), bar(run.oil, run.maxOil, 'lamp', 'Lamp oil')), chips({ ward: look.ward, burn: f.burn, weak: f.weak, exposed: f.exposed }, you), popsFor(null)),
        h('.row', {}, h('b', {}, 'Effort'), h('span', { ariaLabel: `${look.effort} effort left` }, Array.from({ length: Math.max(3, f.effort) }, (_, i) => h('i.dot' + (i < f.effort ? '.on' : '')))), h('span.grow.faint', {}, busy ? '' : `Turn ${f.turn}`),
          h('button', { id: 'items', disabled: !ready || !items, onclick: bag }, key('Q'), `Items ${run.items.length}`), h('button.main', { id: 'end-turn', disabled: !ready, onclick: end }, key('Enter'), 'End turn')),
        h('.skills', {}, buttons)));
    }
    function choose(change) {
      if (busy) return;
      busy = true; look = session.run.look;
      session.act(change); catchUp();
    }
    function use(s) {
      if (busy) return;
      const run = session.run, rest = run.fight.waits[s.id];
      if (run.canUse(s)) { const t = target(); choose(r => r.use(s, t)); return; }
      line = rest ? `${s.name} is ready in ${count(rest, 'turn')}.` : `Not enough ${run.fight.effort < s.cost ? 'effort' : 'oil'} for ${s.name}.`;
      draw();
    }
    const end = () => choose(r => r.endTurn());
    function bag() {
      if (busy || !session.run.items.some((_, i) => session.run.canUseItem(i))) return;
      const d = dialog('Use an item', (_, close) => session.run.items.map((id, i) => session.run.canUseItem(i) ? choice(i + 1, Item.find(id).name, Item.find(id).text, '', () => { close(); const t = target(); choose(r => r.useItem(i, t)); }, null, { id: `item-${i}` }) : null));
      d.addEventListener('keydown', e => { d.querySelector(`#item-${e.key - 1}`)?.click(); });
    }

    /** Plays back what happened, then asks for the next tap, or hands the turn over, or leaves. */
    async function catchUp() {
      busy = true;
      for (const m of session.takeMoments()) { await showMoment(m); if (!live()) return; }
      const run = session.run, f = run.fight;
      look = run.look;
      if (run.stage !== 'fight') {
        line = run.stage === 'over' && !run.won ? 'The lamp goes out.' : 'The way is clear.';
        draw(); await wait(0.9);
        if (live()) { session.turnPage(); show(); }
        return;
      }
      if (!f.swing && !f.blow) { acting = null; line = 'Your turn.'; busy = false; draw(); return; }
      const isBlock = !!f.blow, ring = session.settings.timing ? run.ring(session.settings.slow) : null;
      // Without timing, and for blows that timing cannot soften, there is nothing to tap.
      if (!ring) {
        if (isBlock && Foe.next(Fight.foe(f, f.blow.foe)).heavy) line = 'Too heavy to block!';
        draw(); await wait(0.35);
        if (live()) settle('good', isBlock);
        return;
      }
      draw();
      const x = f.swing ?? f.blow, timing = await tapRing(ring, isBlock, x.of > 1 ? `${x.of - x.left + 1} of ${x.of}` : '');
      if (!live()) return;
      if (timing !== 'miss') pop(isBlock ? null : f.swing.target ?? target(), timing === 'perfect' ? 'Perfect!' : 'Good', timing === 'perfect' ? 'lamp' : 'grow');
      settle(timing, isBlock);
    }
    function settle(timing, isBlock) { session.act(r => { if (isBlock) r.block(timing); else r.land(timing); }); catchUp(); }

    function pop(foe, text, tone) {
      const p = { foe, text, tone };
      pops = [...pops.slice(-2), p];
      setTimeout(() => { pops = pops.filter(x => x !== p); if (live() && !document.getElementById('ring')) draw(); }, 900 / fast);
    }
    async function showMoment({ beat: b, look: l }) {
      const name = id => Foe.name(l.foes.find(e => e.id === id));
      let pause = 0.4;
      look = l;
      switch (b.k) {
        case 'foeHurt': pop(b.id, `−${b.n}`, b.timing === 'perfect' ? 'lamp' : 'grow'); pause = 0.32; break;
        case 'foeBurned': pop(b.id, `−${b.n}`, 'lamp'); line = `${name(b.id)} burns.`; break;
        case 'foeShielded': pop(b.id, 'Ward', 'steel'); break;
        case 'foeDown': line = `${name(b.id)} goes down.`; pause = 0.55; break;
        case 'foeBroken': pop(b.id, 'Broken!', 'lamp'); line = `${name(b.id)} loses its footing and its next move.`; pause = 0.75; break;
        case 'foeUp': acting = b.id; line = `${name(b.id)} finds its feet.`; pause = 0.7; break;
        case 'foeActs': { acting = b.id; const n = Foe.next(l.foes.find(e => e.id === b.id)); line = `${name(b.id)}: ${n.name}`; pause = n.kind === 'attack' ? 0.6 : 0.9; break; }
        case 'foeAngry': pop(b.id, '!', 'blood'); line = `${name(b.id)} changes its habits.`; pause = 1.1; break;
        case 'joined': line = `${name(b.id)} joins in.`; pause = 0.8; break;
        case 'hurt': pop(null, `−${b.n}`, 'blood'); pause = 0.45; break;
        case 'burned': pop(null, `−${b.n}`, 'lamp'); line = 'You are burning.'; pause = 0.6; break;
        case 'warded': pop(null, `+${b.n} ward`, 'steel'); pause = 0.3; break;
        case 'blocked': pop(null, 'Blocked', 'steel'); break;
        case 'evaded': pop(null, 'Missed you', 'grow'); pause = 0.5; break;
        case 'healed': pop(null, `+${b.n}`, 'moss'); break;
        case 'oil': pop(null, b.n > 0 ? `+${b.n} oil` : `−${-b.n} oil`, 'lamp'); pause = 0.25; break;
        case 'effort': pop(null, `+${b.n} effort`, 'lamp'); pause = 0.3; break;
        case 'saved': line = 'Not yet. You get back up.'; pause = 1.2; break;
        case 'yourTurn': acting = null; pause = 0.15; break;
      }
      draw();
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
    draw();
    wait(0.5).then(() => { if (live()) catchUp(); });
  }

  /** The closing ring. The whole window takes the click, so the eye can stay on the ring. */
  function tapRing(ring, isBlock, label) {
    return new Promise(done => {
      const start = performance.now() + 100, tone = isBlock ? '#83b4dc' : '#f5b642', size = 350;
      const canvas = h('canvas', { width: size * 2, height: size * 2, style: `width:${size}px;height:${size}px` }), veil = h('div', { id: 'ring', role: 'button', ariaLabel: isBlock ? 'Press Space as the ring closes to block' : 'Press Space as the ring closes to hit harder' }, canvas);
      const g = canvas.getContext('2d'); g.scale(2, 2); g.textAlign = 'center';
      const circle = (r, width, style, alpha = 1) => { g.globalAlpha = alpha; g.lineWidth = width; g.strokeStyle = style; g.beginPath(); g.arc(size / 2, size / 2, Math.max(0, r), 0, 7); g.stroke(); g.globalAlpha = 1; };
      let over = false;
      const finish = timing => { if (over) return; over = true; clearTimeout(late); window.removeEventListener('ring-tap', tap); veil.remove(); done(timing); };
      const tap = e => finish(ring.judge(((e.detail || performance.now()) - start) / 1000));
      const late = setTimeout(() => finish('miss'), 100 + ring.end * 1000);
      window.addEventListener('ring-tap', tap);
      veil.addEventListener('pointerdown', e => finish(ring.judge((e.timeStamp - start) / 1000)));
      (function frame() {
        if (over) return;
        const left = Math.min(1, 1 - (performance.now() - start) / 1000 / ring.seconds);
        g.clearRect(0, 0, size, size);
        // The band to land in, and the mark at its heart.
        circle(64, 210 * ring.good / ring.seconds, tone, 0.25); circle(64, 4, '#f1e9d8'); circle(64 + 105 * left, 7, tone);
        g.fillStyle = '#f1e9d8'; g.font = '600 30px Georgia, serif'; g.fillText(isBlock ? 'Block' : 'Hit', size / 2, size / 2 + (label ? 2 : 10));
        if (label) { g.font = '16px "Segoe UI", sans-serif'; g.fillText(label, size / 2, size / 2 + 24); }
        requestAnimationFrame(frame);
      })();
      document.body.append(veil);
    });
  }

  // The end
  function over() {
    const run = session.run, pay = session.payout, t = run.tally, home = () => { session.leave(); show(); };
    root.replaceChildren(h('.stack.narrow', {}, h('h1', { id: 'ending' }, run.won ? 'The ninth lamp is lit' : 'The lamp went out'),
      h('p.faint', {}, run.won ? 'Far above, a street you know turns gold, and someone at a window wonders who remembered.' : `Floor ${run.floorNumber}, ${Region.floorName(run.floorNumber)}. Ended by: ${run.ending}.`),
      pay ? [h('h1.lamp', { id: 'payout' }, `${pay.embers} embers`), pay.feats.map(id => Feat.all.find(f => f.id === id)).map(f => plate(f.name, f.text, `+${f.embers}`, 'lamp')), pay.newDepth ? h('b', {}, `Depth ${session.profile.deepest} is open.`) : null] : null,
      h('.facts', {}, [['Villains beaten', t.kills], ['Lamps lit', t.lamps], ['Perfect hits', t.perfectHits], ['Perfect blocks', t.perfectBlocks], ['Hardest hit', t.bestHit], ['Checks passed', t.checksPassed]].map(([a, b]) => h('.card', {}, h('span.faint', {}, a), h('b', {}, b)))),
      h('button.main', { id: 'to-guild', onclick: home }, key('Enter'), 'To the Guild')));
    keys = (k, e) => { if (k === 'Enter' && !e.repeat) { home(); return true; } return false; };
  }

  U.session = session;
  show();
})(globalThis.Undercroft);
