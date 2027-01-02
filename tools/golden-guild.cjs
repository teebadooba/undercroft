// The Guild: what can be bought, what a finished run pays, and which saved books are accepted.
const { U, write, parts } = require('./golden.cjs');
parts.guild = () => {
  const { Profile, Upgrade, Kit, Tally } = U, snap = p => JSON.parse(JSON.stringify(p));
  const p = new Profile(); p.embers = 900;
  const buys = [];
  for (let round = 0; round < 3; round++) for (const u of Upgrade.all) { const price = p.price(u), could = p.canBuy(u); p.buy(u); buys.push({ id: u.id, price, could, embers: p.embers, rank: p.rank(u.id) }); }
  const run = (id, o, t = {}) => ({ id, won: false, depth: 0, floorNumber: 1, embers: 10, skills: [{ id: 'shoulder', level: 1 }], ...o, tally: { ...Tally(), ...t } });
  const runs = [
    run(11, { floorNumber: 2, embers: 31 }),
    run(12, { floorNumber: 4, embers: 80 }, { untouched: 5, perfectBlocks: 25 }),
    run(13, { floorNumber: 7, embers: 140, skills: [{ id: 'shoulder', level: 3 }] }, { perfectHits: 40, bestHit: 80, broken: 12, burned: 250, checksPassed: 8 }),
    run(14, { floorNumber: 9, won: true, depth: 0, embers: 300 }, { bosses: 3, itemsUsed: 0 }),
    run(14, { floorNumber: 9, won: true, depth: 0, embers: 300 }, { bosses: 3 }),
    run(15, { floorNumber: 9, won: true, depth: 1, embers: 310 }, { bosses: 3, itemsUsed: 2 }),
    run(16, { floorNumber: 9, won: true, depth: 0, embers: 200 }),
    run(17, { floorNumber: 5, depth: 2, embers: 55 }, { bosses: 1, itemsUsed: 1 }),
  ];
  const q = new Profile(), closes = runs.map(r => { const payout = q.close(r); return { run: r, payout, after: snap(q) }; });
  const deep = new Profile(); deep.deepest = 8; deep.depth = 8;
  const top = [run(21, { won: true, depth: 4, floorNumber: 9, embers: 1 }), run(22, { won: true, depth: 8, floorNumber: 9, embers: 1 })].map(r => ({ run: r, payout: deep.close(r), after: snap(deep) }));
  const sound = [{}, { embers: 12, kit: 'bell' }, { embers: -1 }, { embers: 1.5 }, { kit: 'sword' }, { deepest: 9 }, { deepest: 8, depth: 8 }, { feats: ['won'] }, { feats: ['nope'] }, { feats: 'won' }, { ranks: { health: 4 } }, { ranks: { health: 5 } }, { ranks: { nope: 1 } }, { ranks: [] }, { ranks: null }, { runs: '3' }, { ranks: { 'kit-bell': 1, 'relic-soup': 1 } }, snap(Profile.full)]
    .map(o => { let ok; try { ok = Profile.from(o).isSound; } catch { ok = false; } return { o, ok: !!ok }; });
  const has = new Profile(); has.ranks['kit-bell'] = 1;
  write('guild', { upgrades: snap(Upgrade.all), training: Upgrade.training.map(u => u.id), fresh: snap(new Profile()), full: snap(Profile.full), afterBuys: snap(p), buys, closes, top, sound, has: Kit.all.map(k => has.has(k.id)) });
};
