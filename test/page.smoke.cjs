// Plays whole runs in a real browser with real key presses and clicks, opened from disk as a person would.
// NODE_PATH=$(npm root -g) node test/page.smoke.cjs [pictures folder]
const { chromium } = require('playwright'), path = require('node:path'), assert = require('node:assert/strict'), fs = require('node:fs');
const page0 = 'file://' + path.join(__dirname, '../index.html'), pics = process.argv[2];
(async () => {
  const browser = await chromium.launch({ executablePath: process.env.CHROME || '/usr/bin/google-chrome', args: ['--no-sandbox'] });
  const errors = [];
  async function open(query, setup) {
    const context = await browser.newContext({ viewport: { width: 1366, height: 768 }, acceptDownloads: true });
    if (setup) await context.addInitScript(setup);
    const page = await context.newPage();
    page.on('pageerror', e => errors.push(e.message)); page.on('console', m => m.type() === 'error' && errors.push(m.text()));
    await page.goto(page0 + query);
    await page.addScriptTag({ path: path.join(__dirname, '../rules/player.js') });
    return page;
  }
  const shot = async (page, name) => { if (pics) { fs.mkdirSync(pics, { recursive: true }); await page.screenshot({ path: path.join(pics, name + '.png') }); } };
  const seen = new Set();

  /** Asks the ported player what to press. Only reads the page's state. */
  const plan = page => page.evaluate(() => {
    const U = Undercroft, s = U.session, run = s.run;
    window.bot ??= new U.Player({ miss: 0, good: 1, careless: 0 }, 1);
    if (s.page === 'guild') return { page: 'guild' };
    if (s.page !== run.stage) return { page: s.page, wait: true };
    const c = run.clone();
    switch (s.page) {
      case 'map': {
        if (document.querySelector('#fight')) return { page: 'map', press: 'Enter' };
        const f = run.floor, low = run.oil < 18;
        if (run.canDescend && (low || !f.wayOn(run.at))) return { page: 'map', press: 'g' };
        const goal = low ? null : f.visibleMarks.filter(m => m.kind.k !== 'foes' && m.kind.k !== 'stairs').map(m => f.path(run.at, m.at)).filter(Boolean).sort((a, b) => a.length - b.length)[0];
        if (goal) { const d = goal[0], x = d.x - run.at.x, y = d.y - run.at.y; return { page: 'map', press: x ? (x > 0 ? 'ArrowRight' : 'a') : y > 0 ? 's' : 'ArrowUp' }; }
        if (low && document.querySelector('#stairs')) return { page: 'map', press: 't' };
        if (document.querySelector('#explore')) return { page: 'map', press: 'e' };
        return { page: 'map', press: document.querySelector('#stairs') ? 't' : 'e' };
      }
      case 'check': {
        if (run.check.result) return { page: 'check', press: 'Enter' };
        bot.check(c); return { page: 'check', press: String(c.check.result.way + 1) };
      }
      case 'reward': {
        const r = run.rewards[0], before = JSON.stringify(run.skills); bot.choose(c);
        const took = r.offers.findIndex(o => { const t = run.clone(); if (t.needsRoom(o)) return false; t.take(o); return JSON.stringify([t.skills, t.relics, t.items, t.hp]) === JSON.stringify([c.skills, c.relics, c.items, c.hp]); });
        if (took >= 0) return { page: 'reward', press: String(took + 1) };
        const full = r.offers.findIndex(o => run.needsRoom(o));
        if (full >= 0 && JSON.stringify(c.skills) !== before) { const id = c.skills.findIndex((k, i) => k.id !== run.skills[i].id); return { page: 'reward', click: `#offer-${r.offers.findIndex(o => o.id === c.skills[id].id)}`, then: `#leave-${id}` }; }
        return { page: 'reward', press: '0' };
      }
      case 'fight': {
        if (document.querySelector('#end-turn')?.disabled !== false) return { page: 'fight', wait: true };
        const m = bot.plan(c);
        if (!m) return { page: 'fight', press: 'Enter' };
        const aim = m.target === null || U.Fight.standing(run.fight).length < 2 ? null : `#foe-${m.target}`;
        return m.skill ? { page: 'fight', aim, press: String(['strike', 'guard', ...run.skills.map(k => k.id)].indexOf(m.skill.id) + 1) } : { page: 'fight', aim, press: 'q', then: `#item-${m.item}` };
      }
      case 'over': return { page: 'over' };
    }
  });
  async function play(page) {
    let presses = 0, idle = 0, key = '';
    for (;;) {
      const p = await plan(page);
      if (!seen.has(p.page)) { seen.add(p.page); await shot(page, p.page); }
      const odd = await page.evaluate(() => /\b(null|undefined|NaN)\b|\[object/.exec(document.body.innerText)?.input); assert(!odd, 'stray text: ' + odd);
      if (p.page === 'over') return presses;
      if (p.wait) { await page.waitForTimeout(8); assert(++idle < 2000, 'page hung on ' + p.page); continue; }
      if (p.aim) await page.click(p.aim);
      if (p.click) await page.click(p.click); else await page.keyboard.press(p.press);
      if (p.then) await page.click(p.then);
      presses++;
      await page.waitForTimeout(6);
      const now = await page.evaluate(() => JSON.stringify([Undercroft.session.page, Undercroft.session.run, !!document.querySelector('#fight')]));
      idle = now === key ? idle + 1 : 0; key = now;
      assert(idle < 2000, 'no key does anything on ' + p.page);
    }
  }

  // 1. Whole runs from the Guild to the end, rings off, until one is won and one is lost.
  let won = 0, lost = 0;
  for (let seed = 1; seed <= 12 && !(won && lost); seed++) {
    const page = await open(`?fast=60&seed=${seed}`), t0 = Date.now();
    assert(await page.locator('dialog[open]').count(), 'help opens the first time');
    if (seed === 1) await shot(page, 'help');
    await page.keyboard.press('Escape');
    if (seed === 1) await shot(page, 'guild');
    await page.click('text=Settings'); await page.uncheck('#timing'); await page.keyboard.press('Escape'); await page.waitForSelector('dialog', { state: 'detached' });
    await page.keyboard.press('Enter');
    const presses = await play(page);
    const end = await page.evaluate(() => { const { run, payout, profile } = Undercroft.session; return { won: run.won, floor: run.floorNumber, ending: run.ending, fights: run.tally.fights, checks: run.seenChecks.length, paid: payout.embers, bank: profile.embers, title: document.querySelector('#ending').textContent }; });
    console.log(`seed ${seed}: ${end.title}, floor ${end.floor}${end.won ? '' : ', ' + end.ending}, ${end.fights} fights, ${end.checks} checks, ${presses} presses, ${end.paid} embers, ${((Date.now() - t0) / 1000).toFixed(0)} s`);
    assert.equal(end.title, end.won ? 'The ninth lamp is lit' : 'The lamp went out'); assert.equal(end.paid, end.bank);
    await shot(page, end.won ? 'won' : 'lost');
    end.won ? won++ : lost++;

    // Unlocks: buy, reload, export, import into an empty browser.
    await page.keyboard.press('Enter');
    await page.click('#buy-health');
    await page.reload();
    const after = await page.evaluate(() => Undercroft.session.profile);
    assert.equal(after.ranks.health, 1); assert.equal(after.embers, end.bank - 20);
    await page.click('text=Save file');
    const [file] = await Promise.all([page.waitForEvent('download'), page.click('#export')]);
    const other = await open(''); await other.keyboard.press('Escape');
    await other.click('text=Save file'); await other.setInputFiles('#import', await file.path());
    await other.waitForSelector('#notice');
    assert.deepEqual(await other.evaluate(() => Undercroft.session.profile.ranks), { health: 1 });
    await other.close(); await page.close();
  }

  // 2. Rings at their real speed.
  const page = await open('?seed=11');
  await page.keyboard.press('Escape'); await page.keyboard.press('Enter');
  await page.evaluate(() => { Undercroft.session.act(r => r.startFight({ k: 'foes', ids: ['hound'], elite: false })); });
  await page.reload();
  assert(await page.evaluate(() => Undercroft.session.isUnderway), 'a run survives a reload mid-fight');
  await page.keyboard.press('Enter');
  const ready = () => page.waitForFunction(() => document.querySelector('#end-turn')?.disabled === false);
  const tally = () => page.evaluate(() => { const { run } = Undercroft.session; return { foe: run.fight.foes[0].hp, hits: run.tally.perfectHits, blocks: run.tally.perfectBlocks, hp: run.hp }; });
  await ready();
  const at = async (ms, press) => { await page.waitForSelector('#ring'); await page.evaluate(ms => new Promise(r => setTimeout(r, ms)), ms); await press(); };
  await page.keyboard.press('1');
  await at(500, () => shot(page, 'ring')); await page.waitForSelector('#ring', { state: 'detached' }); await ready();
  const a = await tally(); assert.equal(a.foe, 67 - 6, 'no press counts as a miss');
  // Presses made inside the page at the exact moment, so this tests the ring and not the test's own delay.
  const exact = (seconds, how) => page.evaluate(([s, how]) => new Promise(r => { const t = performance.now(), go = () => { if (performance.now() - t < s * 1000) return requestAnimationFrame(go); if (how === 'key') document.dispatchEvent(new KeyboardEvent('keydown', { key: ' ', bubbles: true, cancelable: true })); else document.querySelector('#ring').dispatchEvent(new PointerEvent('pointerdown', { bubbles: true })); r(); }; go(); }), [seconds, how]);
  await page.evaluate(() => { new MutationObserver(l => l.forEach(m => m.addedNodes.forEach(n => { if (n.id === 'ring') window.ringAt = performance.now(); }))).observe(document.body, { childList: true }); });
  const tapAt = async (seconds, how) => { await page.waitForSelector('#ring'); const gone = await page.evaluate(() => (performance.now() - window.ringAt) / 1000); await exact(Math.max(0, 0.1 + seconds - gone), how); await page.waitForSelector('#ring', { state: 'detached' }); };
  await page.keyboard.press('1'); await tapAt(0.95, 'key'); await ready();
  const b = await tally(); assert.equal(b.hits, 1); assert.equal(b.foe, a.foe - 9, 'a press on the line is perfect');
  await page.keyboard.press('Enter'); await tapAt(1.05, 'click'); await ready();
  const c = await tally(); assert.equal(c.blocks, 1); assert.equal(c.hp, b.hp - 5, 'a perfect block leaves 5 of 15');
  console.log('rings: miss, perfect hit by Space and perfect block by click all counted');

  // Clicking a tile walks there.
  const walker = await open('?seed=3'); await walker.keyboard.press('Escape'); await walker.keyboard.press('Enter');
  const spot = await walker.evaluate(() => { const { run } = Undercroft.session, f = run.floor; let best = null; for (let i = 0; i < 117; i++) { const p = { x: i % 9, y: Math.floor(i / 9) }, w = f.path(run.at, p); if (w && !f.mark(p) && (!best || w.length > best.n)) best = { ...p, n: w.length }; } return best; });
  assert(spot.n > 1);
  for (let i = 0; i < 6 && !(await walker.evaluate(s => { const { at } = Undercroft.session.run; return at.x === s.x && at.y === s.y; }, spot)); i++) { await walker.click(`#board > :nth-child(${spot.y * 9 + spot.x + 1})`); await walker.waitForTimeout(1200); }
  assert.deepEqual(await walker.evaluate(() => Undercroft.session.run.at), { x: spot.x, y: spot.y }, 'a click walks to the tile');
  console.log(`mouse: walked ${spot.n} tiles to a clicked tile`);

  if (pics) {
    const set = (page, f) => page.evaluate(f).then(() => page.reload()).then(() => page.keyboard.press('Enter')).then(() => page.waitForTimeout(900));
    await set(walker, () => { Undercroft.session.act(r => r.floor.lightAll()); }); await shot(walker, 'map-lit');
    await set(walker, () => { Undercroft.session.act(r => { r.skills = ['shoulder', 'brace', 'spill', 'sweep', 'flurry'].map(id => ({ id, level: 2 })); r.startFight({ k: 'foes', ids: ['nipper', 'reader', 'spitter'], elite: false }); }); }); await shot(walker, 'crowd');
  }

  // 3. A storage that refuses, and a damaged save.
  const bad = await open('', () => { Object.defineProperty(window, 'localStorage', { get() { throw Error('no'); } }); });
  await bad.keyboard.press('Escape'); assert(await bad.locator('text=not letting the page save').count());
  const torn = await open('', () => localStorage.setItem('undercroft-run', '{{{')); await torn.keyboard.press('Escape'); assert(await torn.locator('#notice').count());
  assert.deepEqual(errors, [], 'no errors in the console');
  assert(won && lost, `won ${won}, lost ${lost}`);
  console.log('all page checks passed; screens seen:', [...seen].join(', '));
  await browser.close();
})().catch(e => { console.error(e); process.exit(1); });
