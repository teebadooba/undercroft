// RunTests.swift, test for test, in the same order. Run with: node --test test/rules.test.cjs
const test = require('node:test'), assert = require('node:assert/strict'), crypto = require('node:crypto');
const U = require('./load.cjs');
const { Run, Profile, Player, Skill, Relic, Check, Upgrade, School, Floor, Mark, Point, Fight, Foe, Ring, Dice, Session, Store, MemoryBox, Learned } = U;
const ok = assert.ok, eq = assert.equal;
const { strike, guardUp, find } = Skill;
const unique = l => new Set(l).size === l.length;

/** Checks that must hold whatever is going on. */
function sound(r) {
  ok(r.isSound);
  ok(r.hp <= r.maxHp && (r.hp > 0 || r.stage === 'over'));
  ok(r.oil >= 0 && r.oil <= r.maxOil);
  ok(r.skills.length <= Run.slots && unique(r.skills.map(s => s.id)));
  ok(r.items.length <= r.pocket);
  ok(unique(r.relics));
  for (const n of [r.hp, r.oil, r.embers, r.dice.state, ...Object.values(r.tally), ...r.fight.foes.flatMap(e => [e.hp, e.poise, e.burn, e.ward])]) ok(Number.isInteger(n), 'every number is whole');
  if (r.stage === 'fight') {
    ok(Fight.isYours(r.fight) || r.fight.swing || r.fight.blow, 'a fight always waits for something');
    ok(Fight.standing(r.fight).length <= 3);
    ok(r.fight.foes.every(e => e.hp <= e.maxHp && e.poise >= 0 && e.burn >= 0 && e.ward >= 0));
  }
}
const reload = r => Run.from(JSON.parse(JSON.stringify(r)));

for (let n = 0; n < 24; n++) test(`every run ends and stays sound ${n}`, () => {
  const profile = n % 2 === 0 ? new Profile() : Profile.full;
  profile.kit = School.allCases[n % 4]; profile.deepest = 8; profile.depth = n % 9;
  let run = new Run(profile, n);
  const player = new Player(n % 3 === 0 ? Player.Hands.skilled : Player.Hands.average, n);
  for (let i = 0; i < 20000 && run.stage !== 'over'; i++) {
    player.act(run);
    sound(run);
    // A run taken out of a file goes on exactly as it was.
    if (i % 60 === 0) { const back = reload(run); assert.deepEqual(back, run); run = back; }
  }
  eq(run.stage, 'over');
});
test('the same choices give the same run', () => {
  const play = () => { const r = new Run(Profile.full, 5); new Player(Player.Hands.average, 9).finish(r); return r; };
  assert.deepEqual(play(), play());
});

// Maps
test('everything can be walked to', () => {
  for (let seed = 0; seed < 300; seed++) {
    const { floor } = new Run(new Profile(), seed), far = floor.reach(floor.start), key = p => p.y * Floor.width + p.x;
    for (const m of floor.marks) ok(far.has(key(m.at)));
    ok(far.get(key(floor.stairs)) >= 8, `stairs too close, seed ${seed}`);
    eq(floor.mark(floor.start), null);
    ok(floor.marks.some(m => m.kind.k === 'lamp'));
  }
});
test('walks go round what stands in the way', () => {
  for (let seed = 0; seed < 100; seed++) {
    const run = new Run(new Profile(), seed), f = run.floor;
    f.lightAll();
    for (const m of f.visibleMarks) {
      const path = f.path(run.at, m.at);
      if (!path) continue;
      ok(Point.same(path.at(-1), m.at) && Point.steps(path[0], run.at) === 1);
      ok(path.slice(0, -1).every(p => f.mark(p)?.hidden ?? true));
    }
  }
});
test('exploring sees the whole floor', () => {
  for (let seed = 0; seed < 60; seed++) {
    const run = new Run(new Profile(), seed), f = run.floor;
    f.marks = []; run.oil = 1000;
    let walks = 0, way;
    while ((way = f.wayOn(run.at)) && walks < 200) { for (const p of way) if (run.step(p)) break; walks++; }
    ok(walks < 200 && [...f.reach(run.at).keys()].every(i => f.seen[i]), `seed ${seed}`);
  }
});
test('the lantern runs down', () => {
  const run = new Run(new Profile(), 3);
  run.oil = 1; run.floor.marks = [];
  run.step(Point.beside(run.at).find(p => run.floor.isOpen(p)));
  ok(run.isDark && run.sight === 1 && run.note);
});

// Fights: a chosen fight, and nothing left to chance.
function start(foes, { skills = [], relics = [] } = {}) {
  const r = new Run(new Profile(), 1);
  r.skills = skills.map(id => Learned(id)); r.relics = relics; r.hp = r.maxHp;
  r.startFight({ k: 'foes', ids: foes, elite: false });
  return r;
}
const foe0 = r => r.fight.foes[0];
test('timing decides how hard a hit lands', () => {
  for (const [timing, damage] of [['miss', 6], ['good', 8], ['perfect', 9]]) {
    const r = start(['hound']);
    r.use(strike); ok(!Fight.isYours(r.fight)); r.land(timing);
    eq(foe0(r).hp, foe0(r).maxHp - damage); eq(r.fight.effort, 2);
  }
});
test('blocking softens a blow and ward holds the rest', () => {
  for (const [timing, lost] of [['miss', 15], ['good', 10], ['perfect', 5]]) {
    const r = start(['hound']);
    r.endTurn(); ok(r.fight.blow); r.block(timing);
    eq(r.hp, r.maxHp - lost); ok(Fight.isYours(r.fight) && r.fight.turn === 2);
  }
  const r = start(['hound']);
  r.use(guardUp); r.use(guardUp); r.use(guardUp);
  ok(r.fight.ward === 18 && !r.canUse(guardUp));
  r.endTurn(); r.block('miss');
  ok(r.hp === r.maxHp && r.fight.ward === 0);
});
test('rings judge taps', () => {
  const ring = new Ring(1, 1);
  eq(ring.judge(1.05), 'perfect'); eq(ring.judge(0.95), 'perfect'); eq(ring.judge(1.15), 'good'); eq(ring.judge(0.85), 'good');
  ok(ring.judge(0.5) === 'miss' && ring.judge(1.3) === 'miss' && ring.end < 1.3);
  const r = start(['hound'], { relics: ['steady'] });
  eq(r.ring(false), null);
  r.use(strike);
  const usual = r.ring(false), slow = r.ring(true);
  ok(slow.seconds > usual.seconds && slow.good > usual.good && usual.perfect > ring.perfect);
  const heavy = start(['bailiff']);
  foe0(heavy).step = 2; heavy.endTurn();
  ok(heavy.fight.blow && heavy.ring(false) === null);
});
test('heavy blows ignore timing', () => {
  const r = start(['bailiff']);
  foe0(r).step = 2;
  const n = r.incoming(foe0(r));
  r.endTurn(); r.block('perfect');
  eq(r.hp, r.maxHp - n);
});
test('broken footing costs a move and hurts more', () => {
  const r = start(['hound'], { skills: ['topple'] });
  r.use(find('topple')); r.land('miss');
  ok(foe0(r).broken); eq(r.damage(strike, foe0(r)), 9);
  r.endTurn();
  ok(r.hp === r.maxHp && Fight.isYours(r.fight) && !foe0(r).broken); eq(foe0(r).poise, foe0(r).maxPoise + 1);
});
test('burn bites and fades', () => {
  const r = start(['hound'], { skills: ['scatter'] });
  r.use(find('scatter')); eq(foe0(r).burn, 7);
  r.endTurn();
  eq(foe0(r).burn, 6); eq(foe0(r).hp, foe0(r).maxHp - 7); eq(foe0(r).poise, foe0(r).maxPoise - 2);
});
test('skills wait their turn', () => {
  const r = start(['bailiff'], { skills: ['haul'] }), haul = find('haul');
  r.use(haul); r.land('good'); ok(!r.canUse(haul));
  r.endTurn(); r.block('perfect'); ok(!r.canUse(haul));
  r.endTurn(); ok(r.canUse(haul));
});
test('sidesteps and echoes', () => {
  const r = start(['hound'], { skills: ['sidestep', 'echo', 'shoulder'] });
  r.use(find('sidestep')); r.endTurn();
  ok(r.hp === r.maxHp && Fight.isYours(r.fight));
  r.use(find('echo')); r.use(find('shoulder')); eq(r.fight.swing.left, 2);
  r.land('miss'); r.land('miss');
  ok(foe0(r).hp <= foe0(r).maxHp - 16);
});
test('bosses change their habits', () => {
  const r = start(['penstock']);
  foe0(r).hp = Math.trunc(foe0(r).maxHp / 2) + 1;
  r.use(strike); r.land('good');
  ok(foe0(r).angry); eq(Foe.next(foe0(r)).name, 'Undertow');
  ok(r.fight.moments.some(m => m.beat.k === 'foeAngry'));
});
test('the one that will not let go', () => {
  const r = start(['hound'], { relics: ['notyet'] });
  r.hp = 1; r.endTurn(); r.block('miss');
  ok(r.stage === 'fight' && r.hp === Math.trunc(r.maxHp / 3));
  r.hp = 1; r.endTurn(); r.block('miss');
  ok(r.stage === 'over' && !r.won); eq(r.ending, 'Lockside Hound');
});
test('winning offers skills', () => {
  const r = start(['nipper']);
  foe0(r).hp = 1; r.use(strike); r.land('miss');
  ok(r.stage === 'reward' && r.rewards[0].kind.k === 'skill' && r.rewards[0].offers.length === 3);
  r.skip(); ok(r.stage !== 'fight');
});
test('a full set makes room', () => {
  const r = start(['nipper'], { skills: ['shoulder', 'haul', 'brace', 'spill', 'trim'] }), grit = { k: 'skill', id: 'grit' };
  r.rewards = [{ kind: { k: 'skill' }, offers: [grit, { k: 'skill', id: 'haul' }] }]; r.stage = 'reward';
  r.take(grit); eq(r.stage, 'reward');
  r.take(grit, 0); assert.deepEqual(r.skills.map(s => s.id), ['grit', 'haul', 'brace', 'spill', 'trim']);
});

// Checks and the Guild
test('odds match the die', () => {
  const r = new Run(new Profile(), 2), odds = r.odds(Check.find('cork').ways[0], true);
  let passed = 0;
  for (let i = 0; i < 4000; i++) { r.stage = 'check'; r.check = { id: 'cork', result: null }; r.oil = 70; r.attempt(0, true); if (r.check.result.passed) passed++; }
  ok(Math.abs(passed / 4000 - odds) < 0.03); eq(r.oil, 65);
});
test('every check has a way that is always open', () => {
  const r = new Run(new Profile(), 2); r.oil = 0;
  for (const c of Check.all) ok(c.ways.some(w => r.canTry(w, false)), c.id);
  for (const n of [1, 2, 3]) eq(Check.all.filter(c => c.region === n).length, 8);
});
test('effects of every outcome are safe', () => {
  for (const c of Check.all) c.ways.forEach((way, i) => { for (const passed of way.bad ? [true, false] : [true]) {
    const r = new Run(new Profile(), 7);
    r.stage = 'check'; r.check = { id: c.id, result: { way: i, die: null, bonus: 0, passed } };
    r.finishCheck(); ok(r.stage !== 'check'); sound(r);
  } });
});
test('embers buy things', () => {
  const p = new Profile(), health = Upgrade.find('health'); p.embers = 100;
  p.buy(health); ok(p.embers === 80 && new Run(p, 1).maxHp === 58);
  p.embers = 0; p.buy(health); eq(p.rank('health'), 1);
  ok(unique(Upgrade.all.map(u => u.id))); eq(Skill.book.length, 32); eq(Relic.all.length, 36); ok(unique(Relic.all.map(r => r.id)));
});
test('winning opens the next depth once', () => {
  const p = new Profile(), r = new Run(p, 1);
  r.end(true, ''); ok(p.close(r).newDepth && p.deepest === 1); ok(!p.close(r).newDepth);
});

// Sessions
test('a run is kept and paid out once', () => {
  const box = new MemoryBox(), s = new Session(new Store(box)), player = new Player(Player.Hands.average, 3);
  s.begin(4); eq(s.page, 'map');
  for (let i = 0; i < 40; i++) { s.act(r => player.act(r)); s.turnPage(); }
  const again = new Session(new Store(box));
  ok(again.isUnderway && again.run.hp === s.run.hp && again.page === 'guild'); assert.deepEqual(again.run.at, s.run.at);
  again.act(r => player.finish(r)); again.turnPage();
  ok(again.page === 'over' && again.payout.embers > 0 && again.profile.embers === again.payout.embers);
  const after = new Session(new Store(box));
  ok(!after.isUnderway && after.profile.embers === again.profile.embers && after.profile.runs === 1);
});
test('a damaged save is put aside', () => {
  for (const bad of ['{"nope":1}', '{{{']) {
    const box = new MemoryBox(); box.setItem('undercroft-run', bad);
    const s = new Session(new Store(box));
    ok(s.run === null && s.notice); eq(box.getItem('undercroft-run-unreadable'), bad);
  }
});

// New here, not in the Swift tests
test('export and import carry the Guild and the run', () => {
  const s = new Session(new Store(new MemoryBox()));
  s.change(p => { p.embers = 77; }); s.begin(4);
  const text = s.exportText(), t = new Session(new Store(new MemoryBox()));
  ok(t.importText(text)); eq(t.profile.embers, 77); assert.deepEqual(t.run, s.run);
  for (const bad of ['', '{}', 'null', text.replace('"embers":77', '"embers":"x"')]) ok(!t.importText(bad));
  eq(t.profile.embers, 77);
});
test('the dice are mulberry32 after one throwaway roll', () => {
  // Worked with 32-bit wrapping integers by the formula in Core.swift, in BigInt, independently of core.js.
  const m = 0xFFFFFFFFn, mul = (a, b) => (a * b) & m;
  for (const seed of [0, 1, 5, 123456789, 2147483647]) {
    let state = BigInt(seed);
    const next = () => { state = (state + 0x6D2B79F5n) & m; let t = state; t = mul(t ^ (t >> 15n), t | 1n); t ^= (t + mul(t ^ (t >> 7n), t | 61n)) & m; return Number(t ^ (t >> 14n)) / 4294967296; };
    next();
    const dice = new Dice(seed);
    for (let i = 0; i < 1000; i++) eq(dice.next(), next());
  }
});
test('a fixed seed gives a stable run', () => {
  const r = new Run(new Profile(), 5); new Player(Player.Hands.average, 9).finish(r);
  const print = crypto.createHash('sha256').update(JSON.stringify({ tally: r.tally, dice: r.dice.state, embers: r.embers, floor: r.floorNumber, won: r.won, skills: r.skills, relics: r.relics })).digest('hex').slice(0, 16);
  eq(print, '593f87ba1599bc9a');
});
