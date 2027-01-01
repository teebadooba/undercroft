// Floors: the maze, what is placed in it, what light shows, and the ways through it.
const { U, write, parts } = require('./golden.cjs');
parts.floors = () => {
  const { Floor, Dice, Point, Mark } = U, snap = o => JSON.parse(JSON.stringify(o));
  const onWay = [{ k: 'foes', ids: ['nipper', 'spitter'], elite: false }, { k: 'check', id: 'wishingtank' }, { k: 'foes', ids: ['reader'], elite: true }];
  const off = [{ k: 'chest' }, { k: 'lamp' }, { k: 'item', id: 'loaf' }, { k: 'foes', ids: ['nipper'], elite: false }, { k: 'check', id: 'twocups' }];
  const out = [];
  for (let seed = 1; seed <= 60; seed++) {
    const dice = new Dice(seed * 7919), guarded = seed % 3 === 0 ? { k: 'foes', ids: ['nipper'], elite: false } : null;
    const f = new Floor(dice, on => on ? onWay.slice(0, 1 + seed % 3) : off.slice(0, 2 + seed % 4), guarded);
    const made = snap(f), names = f.marks.map(Mark.name);
    const came = f.light(f.start, 2).map(m => m.id), lit = snap(f.seen);
    const wayOn1 = f.wayOn(f.start);
    const steps = [];
    let at = f.start;
    for (let n = 0; n < 6; n++) { const w = f.wayOn(at); if (!w) break; at = w.at(-1); steps.push({ to: at, len: w.length, came: f.light(at, 2).map(m => m.id) }); }
    const visible = f.visibleMarks.map(m => m.id), pathBack = f.path(at, f.start), pathStairs = f.path(f.start, f.stairs), pathSelf = f.path(at, at);
    const reach3 = [...f.reach(f.start, 3)].sort((a, b) => a[0] - b[0]);
    const copy = f.clone(); copy.hear(); const heard = snap(copy.seen);
    f.hide({ k: 'foes', ids: ['nipper'], elite: false }, dice); f.hide({ k: 'chest' }, dice);
    const hidden = snap(f.marks), markAtStairs = f.mark(f.stairs)?.id ?? null;
    f.lightAll();
    out.push({ seed, guarded, made, names, came, lit, wayOn1, steps, visible, pathBack, pathStairs, pathSelf, reach3, heard, hidden, markAtStairs, afterSeen: f.visibleMarks.map(m => m.id), state: dice.state,
      probes: [Point(-1, 0), Point(0, 0), Point(1, 1), Point(8, 12), Point(9, 3), f.start].map(p => [f.isOpen(p), f.isSeen(p)]) });
  }
  write('floors', out);
};
