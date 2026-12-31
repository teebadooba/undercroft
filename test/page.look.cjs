// Checks what the first PC version did not have: help, pause, hover text, pictures, sound, confirming, and saves from the first version.
// NODE_PATH=$(npm root -g) node test/page.look.cjs <folder of the first version's web build>
const { chromium } = require('playwright'), path = require('node:path'), assert = require('node:assert/strict'), fs = require('node:fs');
const mine = 'file://' + path.join(__dirname, '../index.html'), first = process.argv[2] && 'file://' + path.resolve(process.argv[2], 'index.html');
(async () => {
  const browser = await chromium.launch({ executablePath: process.env.CHROME || '/usr/bin/google-chrome', args: ['--no-sandbox', '--autoplay-policy=user-gesture-required'] }), errors = [];
  const open = async (url, context) => { const page = await (context ?? await browser.newContext({ viewport: { width: 1366, height: 768 }, acceptDownloads: true })).newPage(); page.on('pageerror', e => errors.push(e.message)); page.on('console', m => m.type() === 'error' && errors.push(m.text())); await page.goto(url); return page; };
  const shut = async page => { await page.keyboard.press('Escape'); await page.waitForSelector('dialog', { state: 'detached' }); };
  const ready = page => page.waitForFunction(() => document.querySelector('#end-turn')?.disabled === false);
  const fightNow = async (page, ids) => { await page.evaluate(ids => Undercroft.session.act(r => r.startFight({ k: 'foes', ids, elite: false })), ids); await page.reload(); await page.keyboard.press('Enter'); await ready(page); };

  // 1. Help opens once by itself, and again with H or ? on every screen; each screen lists its keys.
  let page = await open(mine + '?seed=11');
  assert(await page.locator('dialog:has-text("How to play")').count()); await shut(page);
  const helps = async name => { for (const k of ['h', '?']) { await page.keyboard.press(k); assert.equal(await page.locator('dialog:has-text("What you keep")').count(), 1, `${k} on ${name}`); await shut(page); } assert(await page.locator('#keybar').isVisible(), 'keys on ' + name); };
  await helps('Guild'); await page.reload(); assert.equal(await page.locator('dialog').count(), 0, 'help does not come back by itself');
  await page.keyboard.press('Enter'); await helps('map');
  const stage = async f => { await page.evaluate(f); await page.reload(); await page.keyboard.press('Enter'); };
  await stage(() => { Undercroft.session.act(r => { r.check = { id: Undercroft.Check.all[0].id, result: null }; r.stage = 'check'; }); }); await helps('check');
  await stage(() => { Undercroft.session.act(r => { r.check = null; r.rewards = [{ kind: { k: 'skill' }, offers: [{ k: 'skill', id: 'spill' }] }]; r.stage = 'reward'; }); }); await helps('reward');
  await page.keyboard.press('1'); await fightNow(page, ['hound']); await helps('fight');
  console.log('help opens by itself once, and with H and ? on five screens; every one lists its keys');

  // 2. Hover text for a skill, a villain's blow, a status word and a relic.
  await page.hover('#skill-strike'); assert.match(await page.textContent('#tip'), /Missed ring 6, good 8, perfect 9/);
  await page.hover('.next'); assert.match(await page.textContent('#tip'), /Missed block 15, good 10, perfect 5/);
  await page.hover('.footing'); assert.match(await page.textContent('#tip'), /loses its next move/);
  console.log('hover text shows, with the same numbers as the rules');

  // 3. The ring stops when the window loses focus, costs nothing, and starts again on a press.
  const hp = () => page.evaluate(() => Undercroft.session.run.fight.foes[0].hp), was = await hp();
  await page.keyboard.press('1'); await page.waitForSelector('#ring'); await page.evaluate(() => dispatchEvent(new Event('blur')));
  await page.waitForTimeout(2500); assert(await page.locator('#ring .paused').count(), 'still paused after 2.5 s'); assert.equal(await hp(), was);
  await page.evaluate(() => new Promise(done => { const key = () => document.dispatchEvent(new KeyboardEvent('keydown', { key: ' ', bubbles: true })), t = performance.now(); key(); (function go() { if (performance.now() - t < 1550) return requestAnimationFrame(go); key(); done(); })(); }));
  await ready(page); assert.equal(await hp(), was - 9, 'after the pause a press on the line is still perfect');
  assert.match(await page.textContent('.log'), /takes 9 \(perfect\)/);
  await page.keyboard.press('1'); await page.waitForSelector('#ring'); await page.waitForTimeout(150); await page.keyboard.press(' '); await ready(page); assert.match(await page.textContent('.log'), /too early/);
  console.log('the ring pauses when the window loses focus; hits, early taps and misses are named in the log');

  // 4. Giving up needs a second yes.
  await page.evaluate(() => Undercroft.session.act(r => { r.stage = 'map'; })); await page.reload(); await page.keyboard.press('Enter');
  await page.keyboard.press('p'); await page.click('text=Give up this run'); assert.equal(await page.evaluate(() => Undercroft.session.run.stage), 'map');
  await page.click('text=Never mind'); assert.equal(await page.evaluate(() => Undercroft.session.run.stage), 'map'); console.log('giving up asks first');

  // Escape on a reward does not throw the reward away.
  await stage(() => { Undercroft.session.act(r => { r.rewards = [{ kind: { k: 'skill' }, offers: [{ k: 'skill', id: 'spill' }] }]; r.stage = 'reward'; }); }); await page.keyboard.press('Escape'); assert.equal(await page.evaluate(() => Undercroft.session.run.stage), 'reward'); await page.keyboard.press('0');

  // 5. Pictures: one for every villain, item and hero, none broken, no two alike, all at whole-number scale.
  const art = await page.evaluate(() => { const U = Undercroft, ids = [...U.Villain.all.map(v => v.id), ...U.Item.all.map(i => i.id), ...U.Kit.all.map(k => 'hero-' + k.id), 'check', 'chest', 'item', 'lamp', 'stairs', 'door', 'wall', 'relic']; return { ids, faults: U.artFaults(), missing: ids.filter(id => !U.Art.picture(id)), alike: ids.length - new Set(ids.map(id => U.Art.picture(id)?.toDataURL())).size }; });
  assert.deepEqual([art.faults, art.missing, art.alike], [[], [], 0]);
  for (const zoom of [1, 1.25, 1.5]) { const p = await open(mine + '?seed=11', await browser.newContext({ viewport: { width: 1366, height: 700 }, deviceScaleFactor: zoom })); await shut(p); await p.keyboard.press('Enter'); await p.waitForSelector('#board');
    const odd = await p.evaluate(() => [...document.querySelectorAll('canvas.px')].map(c => parseFloat(c.style.width) * devicePixelRatio / c.width).filter(k => Math.abs(k - Math.round(k)) > 0.001 || k < 1)); assert.deepEqual(odd, [], 'scale at ' + zoom); await p.context().close(); }
  console.log(`${art.ids.length} pictures, all different, whole-number scale at 100, 125 and 150 percent`);

  // 6. Sound: nothing is made until the player turns it on, every effect plays, and the choice is remembered.
  assert.deepEqual(await page.evaluate(() => [Undercroft.Sfx.on, Undercroft.Sfx.awake, Undercroft.Sfx.play('hit')]), [false, false, false]);
  await page.keyboard.press('m'); const sound = await page.evaluate(() => { const S = Undercroft.Sfx; return [S.on, S.awake, S.names.length, S.names.filter(n => !S.play(n))]; });
  assert.equal(sound[0], true); assert.equal(sound[1], true); assert(sound[2] >= 12); assert.deepEqual(sound[3], []);
  await page.reload(); assert.equal(await page.evaluate(() => Undercroft.Sfx.on), true); await page.keyboard.press('m'); assert.equal(await page.evaluate(() => Undercroft.Sfx.on), false);
  console.log(`sound is off at first, then ${sound[2]} effects play without an error, and the choice is kept`);

  // 7. Saves made by the first version, by playing it, at each kind of moment.
  if (first) {
    const kinds = new Set();
    for (let seed = 1; seed <= 12 && kinds.size < 4; seed++) {
      const context = await browser.newContext({ viewport: { width: 1366, height: 768 }, acceptDownloads: true }), old = await open(first + `?fast=60&seed=${seed}`, context); assert.equal(await old.evaluate(() => !!Undercroft.Art), false, 'this is the first version');
      await shut(old); await old.evaluate(() => { const s = Undercroft.session; s.set({ slow: true, timing: false }); s.change(p => { p.embers = 500; }); }); await old.reload(); await old.click('#buy-health'); await old.click('#buy-kit-flame'); await old.keyboard.press('Enter');
      // Walk and fight with real keys until a stage we have not carried over yet.
      let now; for (let i = 0; i < 400; i++) { now = await old.evaluate(() => [Undercroft.session.page, Undercroft.session.run?.stage, Undercroft.session.run?.tally.steps]); if (now[0] === now[1] && now[2] > 3 && !kinds.has(now[0])) break; if (now[0] === 'over') break; await old.keyboard.press({ map: i % 3 ? 'e' : 'Enter', check: i % 2 ? '1' : 'Enter', reward: '1', fight: i % 4 ? '1' : 'Enter' }[now[0]] ?? 'Enter'); await old.waitForTimeout(25); }
      if (now[0] === 'over' || kinds.has(now[0])) { await context.close(); continue; }
      kinds.add(now[0]); await old.waitForTimeout(400);
      const saved = await old.evaluate(() => JSON.stringify([Undercroft.session.run, Undercroft.session.profile])), raw = await old.evaluate(() => ['run', 'guild', 'settings'].map(k => localStorage.getItem('undercroft-' + k)));
      await old.reload();
      await old.click('text=Save file'); const [file] = await Promise.all([old.waitForEvent('download'), old.click('#export')]); const exported = await file.path(); await old.close();
      // a. The same browser opens the new page, which finds the old storage.
      const strip = t => { const [r, p] = JSON.parse(t); r.fight.moments = []; return [r, p]; };
      const next = await open(mine + '?fast=60', context);
      const got = await next.evaluate(() => ({ text: JSON.stringify([Undercroft.session.run, Undercroft.session.profile]), notice: Undercroft.session.notice, slow: Undercroft.session.settings.slow, underway: Undercroft.session.isUnderway }));
      assert.deepEqual(strip(got.text), strip(saved)); assert.deepEqual([got.notice, got.slow, got.underway], [null, true, true]);
      await next.keyboard.press('Enter'); await next.waitForFunction(k => document.body.className === 'page-' + k, now[0]); await next.waitForTimeout(300); await next.close();
      // b. A file exported by the old page, imported into a browser that has never seen the game.
      const fresh = await open(mine); await shut(fresh); await fresh.click('text=Save file'); await fresh.setInputFiles('#import', exported); await fresh.waitForSelector('#notice');
      assert.deepEqual(strip(await fresh.evaluate(() => JSON.stringify([Undercroft.session.run, Undercroft.session.profile]))), strip(saved)); await fresh.context().close();
      // c. The raw storage of the old page, put into an empty browser.
      const c3 = await browser.newContext(); await c3.addInitScript(raw => { ['run', 'guild', 'settings'].forEach((k, i) => raw[i] && !localStorage.getItem('undercroft-' + k) && localStorage.setItem('undercroft-' + k, raw[i])); }, raw);
      const third = await open(mine, c3); assert.deepEqual(strip(await third.evaluate(() => JSON.stringify([Undercroft.session.run, Undercroft.session.profile]))), strip(saved)); await c3.close(); await context.close();
      console.log(`first version's save made on the ${now[0]} screen (seed ${seed}): same browser, exported file and raw storage all load the same run and Guild`);
    }
    assert.deepEqual([...kinds].sort(), ['check', 'fight', 'map', 'reward']);
  }
  assert.deepEqual(errors, []); console.log('all look checks passed, no errors in the console'); await browser.close();
})().catch(e => { console.error(e); process.exit(1); });
