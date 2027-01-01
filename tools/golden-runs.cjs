// Whole runs played by the test bot. Every act is recorded as one checksum of the state,
// with the whole saved run at a few points and at the end.
// node tools/golden-runs.cjs <run> <act> prints the numbers behind one checksum, for finding a difference.
const fs = require('node:fs'), path = require('node:path');
const { U, parts, out, zlib } = require('./golden.cjs');
const stages = ['map', 'fight', 'check', 'reward', 'over'];
/** The numbers a checksum is made from. Keep in step with tests/test_runs.gd. */
const digest = run => {
  const f = run.fight;
  return [stages.indexOf(run.stage), run.floorNumber, run.at.x, run.at.y, run.hp, run.oil, run.embers, run.dice.state, run.rewards.length, run.skills.length, run.relics.length, run.items.length,
    run.floor.marks.length, run.floor.seen.filter(Boolean).length, f.turn, f.effort, f.ward, f.burn, f.weak, f.exposed, f.evade, f.nextHit, f.stoke, f.swing ? f.swing.left : -1, f.blow ? f.blow.left : -1,
    ...f.foes.flatMap(e => [e.hp, e.poise, e.ward, e.burn, e.weak, e.exposed, e.step, e.might, e.broken ? 1 : 0, e.angry ? 1 : 0])];
};
const sum = list => { let h = 0x811C9DC5; for (const v of list) h = Math.imul(h ^ v, 16777619) >>> 0; return h; };
const shotsAt = [1, 60, 400, 1500];
const cases = () => {
  const { Profile, Player, Kit } = U, out = [];
  for (const hands of ['poor', 'average', 'skilled']) for (const full of [false, true]) for (let i = 0; i < 15; i++) {
    out.push({ hands, full, seed: 1000 + i, bot: i + 7, depth: full ? i % 9 : 0, kit: full ? Kit.all[i % Kit.all.length].id : 'hook' });
  }
  return out;
};
const play = (c, each) => {
  const { Run, Player, Profile } = U, profile = c.full ? Profile.full : new Profile();
  if (c.full) { profile.deepest = 8; profile.depth = c.depth; profile.kit = c.kit; }
  const run = new Run(profile, c.seed), bot = new Player(Player.Hands[c.hands], c.bot);
  each(run, 0);
  let n = 0;
  while (run.stage !== 'over' && n < 20000) { bot.act(run); n += 1; each(run, n); }
  return run;
};
parts.runs = () => {
  const snap = o => JSON.parse(JSON.stringify(o));
  let acts = 0;
  const runs = cases().map(c => {
    const sums = [], rings = [], shots = {};
    const end = play(c, (run, n) => {
      sums.push(sum(digest(run)));
      if (shotsAt.includes(n)) shots[n] = snap(run);
      if (run.stage === 'fight' && (run.fight.swing || run.fight.blow) && rings.length < 40) { const r = run.ring(false), s = run.ring(true); rings.push(r ? [n, r.seconds, r.good, r.perfect, s.seconds, s.end] : [n]); }
    });
    acts += sums.length;
    return { ...c, sums, rings, shots, end: snap(end) };
  });
  console.log('acts', acts, 'won', runs.filter(r => r.end.won).length, 'floors', runs.map(r => r.end.floorNumber).join(''));
  const file = path.join(out, 'runs.json.gz');
  fs.writeFileSync(file, zlib.gzipSync(JSON.stringify(runs), { level: 9 }));
  console.log('runs', fs.statSync(file).size, 'bytes');
};
module.exports = { digest, sum, cases, play };
if (require.main === module) {
  const [which, act] = process.argv.slice(2).map(Number);
  play(cases()[which], (run, n) => { if (n === act) console.log(JSON.stringify(digest(run)), sum(digest(run)), JSON.stringify(run.fight.swing), JSON.stringify(run.fight.blow), run.note); });
}
