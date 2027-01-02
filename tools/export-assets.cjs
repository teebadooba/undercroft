// Saves every picture in art.js as a PNG and every sound in sfx.js as a WAV, for the Godot version.
// NODE_PATH=$(npm root -g) node tools/export-assets.cjs
// The pictures are drawn by the browser game's own code, one file pixel for each picture pixel.
// The sounds are played by the browser game's own code into a recorder instead of the speakers, at its usual volume.
const fs = require('node:fs'), path = require('node:path'), { chromium } = require('playwright');
const root = path.join(__dirname, '..'), art = path.join(root, 'game/art'), sound = path.join(root, 'game/sound'), page1 = 'file://' + path.join(root, 'index.html');
const rate = 44100;

function ids() {
  const src = fs.readFileSync(path.join(root, 'art.js'), 'utf8'), cut = src.indexOf('const small'), names = s => [...s.matchAll(/^\s+'?([\w-]+)'?: '/gm)].map(m => m[1]);
  const big = names(src.slice(0, cut)), small = names(src.slice(cut));
  return [...big, ...small.map(n => big.includes(n) ? n + '-small' : n)];
}
function wav(samples) {
  let end = samples.length;
  while (end > 0 && Math.abs(samples[end - 1]) < 1e-4) end -= 1;
  end = Math.min(samples.length, end + Math.round(rate * 0.02));
  const b = Buffer.alloc(44 + end * 2);
  b.write('RIFF', 0); b.writeUInt32LE(36 + end * 2, 4); b.write('WAVEfmt ', 8); b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22);
  b.writeUInt32LE(rate, 24); b.writeUInt32LE(rate * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(end * 2, 40);
  for (let i = 0; i < end; i++) b.writeInt16LE(Math.round(Math.max(-1, Math.min(1, samples[i])) * 32767), 44 + i * 2);
  return { file: b, seconds: end / rate, peak: Math.max(...samples.slice(0, end).map(Math.abs)) };
}

(async () => {
  fs.mkdirSync(art, { recursive: true }); fs.mkdirSync(sound, { recursive: true });
  const browser = await chromium.launch();
  const page = await browser.newPage();
  await page.goto(page1);
  const faults = await page.evaluate(() => Undercroft.artFaults());
  if (faults.length) throw new Error('art faults: ' + faults.join('; '));
  const list = ids();
  for (const id of list) {
    const data = await page.evaluate(id => { const c = Undercroft.Art.picture(id); return c ? [c.width, c.toDataURL('image/png')] : null; }, id);
    if (!data) throw new Error('no picture ' + id);
    fs.writeFileSync(path.join(art, id + '.png'), Buffer.from(data[1].split(',')[1], 'base64'));
  }
  const palette = await page.evaluate(() => Undercroft.Art.palette);
  const names = await page.evaluate(() => Undercroft.Sfx.names);
  await page.close();
  const made = [];
  for (const name of names) {
    const p = await browser.newPage();
    await p.addInitScript(rate => {
      // The same noise every time, so the files do not change from one export to the next.
      let s = 12345; Math.random = () => { s = (s + 0x6D2B79F5) >>> 0; let t = s; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
      window.AudioContext = function () { const c = new OfflineAudioContext(1, rate * 3, rate); c.resume = () => Promise.resolve(); window.__ac = c; return c; };
    }, rate);
    await p.goto(page1);
    const samples = await p.evaluate(async name => { Undercroft.Sfx.set(true, 0.5); if (!Undercroft.Sfx.play(name)) return null; const b = await window.__ac.startRendering(); return Array.from(b.getChannelData(0)); }, name);
    if (!samples) throw new Error('no sound ' + name);
    const w = wav(samples);
    fs.writeFileSync(path.join(sound, name + '.wav'), w.file);
    made.push(`${name} ${w.seconds.toFixed(2)}s peak ${w.peak.toFixed(2)}`);
    await p.close();
  }
  await browser.close();
  fs.writeFileSync(path.join(root, 'game/data/palette.json'), JSON.stringify(palette));
  console.log(`${list.length} pictures, ${names.length} sounds`); console.log(made.join('\n'));
})().catch(e => { console.error(e); process.exit(1); });
