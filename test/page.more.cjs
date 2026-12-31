// More page checks (add `rings` as the second argument for one whole run with rings on, at their real speed).
// Plays in a real browser with real key presses and clicks, opened from disk as a person would.
// NODE_PATH=$(npm root -g) node test/page.more.cjs "" [rings]     FAST=1 keeps every pause at its real length too.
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

  if (process.argv[3] === 'rings') {
    const page = await open(`?fast=${process.env.FAST || 60}&seed=6`); await page.keyboard.press('Escape'); await page.waitForSelector('dialog', { state: 'detached' });
    await page.evaluate(() => { window.taps = 0; new MutationObserver(() => { if (!document.querySelector('#ring') || window.on) return; window.on = true; const r = Undercroft.session.run.ring(false); setTimeout(() => { window.on = false; window.taps++; document.dispatchEvent(new KeyboardEvent('keydown', { key: ' ', bubbles: true })); }, 100 + r.seconds * 1000 - 10); }).observe(document.body, { childList: true }); });
    await page.keyboard.press('Enter'); const presses = await play(page);
    console.log('rings on:', presses, await page.evaluate(() => { const { run } = Undercroft.session; return JSON.stringify({ taps, won: run.won, floor: run.floorNumber, ending: run.ending, ph: run.tally.perfectHits, pb: run.tally.perfectBlocks }); }));
  } else {
    const page = await open('?fast=60&seed=4', () => { if (!localStorage.getItem('undercroft-guild')) localStorage.setItem('undercroft-guild', JSON.stringify({ embers: 0, ranks: { second: 2, head: 1 }, feats: [], runs: 3, wins: 2, bestFloor: 9, deepest: 2, closed: 1, kit: 'hook', depth: 0 })); });
    await page.keyboard.press('Escape'); await page.waitForSelector('dialog', { state: 'detached' });
    await page.click('[aria-label=Deeper]'); await page.click('[aria-label=Deeper]'); assert(await page.isDisabled('[aria-label=Deeper]'));
    await page.keyboard.press('Enter');
    assert.deepEqual(await page.evaluate(() => { const { run, page } = Undercroft.session; return [run.depth, page, run.rerolls]; }), [2, 'reward', 2]);
    const offers = () => page.evaluate(() => JSON.stringify(Undercroft.session.run.rewards[0].offers)), was = await offers();
    await page.keyboard.press('r'); assert.notEqual(await offers(), was); assert.equal(await page.evaluate(() => Undercroft.session.run.rerolls), 1);
    await page.keyboard.press('1'); await page.keyboard.press('p'); await page.click('text=Give up this run'); await page.click('dialog >> text=/^Give up$/');
    assert.equal(await page.textContent('#ending'), 'The lamp went out'); await page.keyboard.press('Enter'); assert.equal(await page.evaluate(() => Undercroft.session.profile.runs), 4);
    console.log('depth picker, look again and giving up work');
  }
  assert.deepEqual(errors, [], 'no errors in the console');
  console.log('all page checks passed; screens seen:', [...seen].join(', '));
  await browser.close();
})().catch(e => { console.error(e); process.exit(1); });
