// A save must be able to leave the page and come back everywhere, also where the browser refuses downloads
// (a sandboxed frame, such as a Claude artifact, or an in-app browser).
// NODE_PATH=$(npm root -g) node test/page.save.cjs
const { chromium } = require('playwright'), path = require('node:path'), assert = require('node:assert/strict'), http = require('node:http'), fs = require('node:fs');
const folder = path.join(__dirname, '..');
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css' };
(async () => {
  // A small web server: the game at /, and at /framed the game inside a frame that refuses downloads.
  const server = http.createServer((req, res) => {
    const url = new URL(req.url, 'http://x');
    if (url.pathname === '/favicon.ico') { res.statusCode = 204; return res.end(); }
    if (url.pathname === '/framed') { res.setHeader('content-type', 'text/html'); return res.end('<!doctype html><iframe id="game" sandbox="allow-scripts allow-same-origin" src="/index.html?seed=3" style="width:1300px;height:740px"></iframe>'); }
    const file = path.join(folder, path.normalize(url.pathname === '/' ? 'index.html' : url.pathname));
    if (!file.startsWith(folder) || !fs.existsSync(file)) { res.statusCode = 404; return res.end(); }
    res.setHeader('content-type', types[path.extname(file)] ?? 'text/plain'); res.end(fs.readFileSync(file));
  }).listen(0, '127.0.0.1');
  await new Promise(done => server.once('listening', done));
  const site = `http://127.0.0.1:${server.address().port}`;
  const browser = await chromium.launch({ executablePath: process.env.CHROME || '/usr/bin/google-chrome', args: ['--no-sandbox'] }), errors = [];
  const context = async () => { const c = await browser.newContext({ viewport: { width: 1366, height: 768 }, acceptDownloads: true }); await c.grantPermissions(['clipboard-read', 'clipboard-write'], { origin: site }); return c; };
  const watch = page => { page.on('pageerror', e => errors.push(e.message)); page.on('console', m => m.type() === 'error' && errors.push(m.text())); return page; };
  const shutHelp = async f => { await f.locator('dialog:has-text("How to play") button:has-text("Close")').click(); };
  const embers = f => f.evaluate(() => Undercroft.session.profile.embers);

  // 1. An ordinary page: Export gives a file, and the same text is on the page with a Copy button.
  const a = await context(), page = watch(await a.newPage());
  await page.goto(site + '/?seed=3'); await shutHelp(page);
  await page.evaluate(() => { Undercroft.session.change(p => { p.embers = 77; }); });
  await page.click('text=Save file');
  const [file] = await Promise.all([page.waitForEvent('download'), page.click('#export')]);
  assert.equal(file.suggestedFilename(), 'undercroft-save.json');
  const saved = fs.readFileSync(await file.path(), 'utf8'); assert.equal(JSON.parse(saved).guild.embers, 77);
  assert.equal(await page.inputValue('#save-text'), saved, 'the save text is shown as well');
  await page.click('#copy'); assert.equal(await page.evaluate(() => navigator.clipboard.readText()), saved, 'Copy puts the save on the clipboard');
  assert.match(await page.textContent('[role=status]'), /Copied/);
  console.log('ordinary page: Export saves a file, shows the same text, and Copy copies it');

  // 2. A frame that refuses downloads: no file, but the text is there and the page does not claim a file was saved.
  const b = await context(), outer = watch(await b.newPage());
  await outer.goto(site + '/framed'); const f = outer.frameLocator('#game'), frame = outer.frame({ url: /index\.html/ });
  await shutHelp(f);
  await frame.evaluate(() => { Undercroft.session.change(p => { p.embers = 31; }); });
  await f.locator('text=Save file').click();
  let got = false; outer.on('download', () => { got = true; });
  await f.locator('#export').click(); await outer.waitForTimeout(700);
  assert.equal(got, false, 'this frame really refuses downloads');
  const framed = await f.locator('#save-text').inputValue(); assert.equal(JSON.parse(framed).guild.embers, 31);
  const status = await f.locator('[role=status]').textContent();
  assert.doesNotMatch(status, /Saved as|in your downloads\.$/, 'no claim that a file was saved'); assert.match(status, /Copy/);
  console.log('frame without downloads: the save text is shown to copy, and nothing claims a file was saved');

  // 3. Pasted text loads into a browser that has never seen the game; nonsense is refused and changes nothing.
  const c = await context(), fresh = watch(await c.newPage());
  await fresh.goto(site + '/'); await shutHelp(fresh); assert.equal(await embers(fresh), 0);
  await fresh.click('text=Save file'); await fresh.fill('#paste', 'not a save'); await fresh.click('#load');
  assert.match(await fresh.textContent('[role=status]'), /not an Undercroft save/); assert.equal(await embers(fresh), 0);
  await fresh.fill('#paste', '  ' + framed + '\n'); await fresh.click('#load'); await fresh.waitForSelector('#notice');
  assert.equal(await embers(fresh), 31); await fresh.reload(); assert.equal(await embers(fresh), 31, 'and it is still there after a reload');
  assert.equal(await fresh.evaluate(() => Undercroft.session.importText('')), false);
  console.log('pasted save text loads in a fresh browser; other text is refused and changes nothing');

  // Chrome notes that a frame opened a dialog before anyone clicked in it. That is the help opening by itself, and is not an error.
  assert.deepEqual(errors.filter(e => !/focus-without-user-activation/.test(e)), []);
  console.log('all save checks passed, no errors in the console');
  await browser.close(); server.close();
})().catch(e => { console.error(e); process.exit(1); });
