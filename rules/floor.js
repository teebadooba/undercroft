// Port of Floor.swift.
(function (U) {
  'use strict';
  const { Point, Villain, Item } = U;
  const width = 9, height = 13, across = (width - 1) / 2, down = (height - 1) / 2;
  const holds = p => p.x >= 0 && p.y >= 0 && p.x < width && p.y < height;
  const index = p => p.y * width + p.x;
  const at = i => Point(i % width, Math.trunc(i / width));
  const same = Point.same;

  /** A mark is { id, at, kind, hidden }. kind is { k: 'foes', ids, elite } | { k: 'check', id } | { k: 'item', id } | { k: 'chest' | 'lamp' | 'stairs' }. */
  const Mark = {
    isFoe: m => m.kind.k === 'foes',
    name(m) {
      switch (m.kind.k) {
        case 'foes': return (m.kind.elite ? 'Hardened ' : '') + m.kind.ids.map(i => Villain.find(i).name).join(', ');
        case 'check': return 'Something odd';
        case 'item': return Item.find(m.kind.id).name;
        case 'chest': return 'A Guild chest';
        case 'lamp': return 'An unlit lamp';
        case 'stairs': return 'The stairs down';
      }
    },
  };

  /** One floor of the undercroft: a small maze that fits on the screen. */
  class Floor {
    constructor(dice, kinds, guarded) {
      const open = Array(width * height).fill(false), cell = (x, y) => Point(2 * x + 1, 2 * y + 1), cells = [];
      for (let y = 0; y < down; y++) for (let x = 0; x < across; x++) cells.push(cell(x, y));
      const isCell = p => cells.some(c => same(c, p));
      // A maze that reaches everywhere.
      const trail = [cell(dice.below(across), down - 1)], start = trail[0];
      open[index(start)] = true;
      while (trail.length) {
        const here = trail.at(-1);
        const next = Point.beside(here).map(p => Point(2 * p.x - here.x, 2 * p.y - here.y)).filter(p => isCell(p) && !open[index(p)]);
        if (!next.length) { trail.pop(); continue; }
        const to = dice.pick(next);
        open[index(Point((here.x + to.x) / 2, (here.y + to.y) / 2))] = true;
        open[index(to)] = true;
        trail.push(to);
      }
      // Extra gaps, so there is more than one way round, and a few rooms.
      for (const c of cells) for (const wall of [Point(c.x + 1, c.y), Point(c.x, c.y + 1)]) if (wall.x < width - 1 && wall.y < height - 1 && dice.chance(0.16)) open[index(wall)] = true;
      for (let n = 0; n < 2; n++) {
        const cx = dice.below(across - 1), cy = dice.below(down - 1), corner = cell(cx, cy);
        for (let y = 0; y < 3; y++) for (let x = 0; x < 3; x++) open[index(Point(corner.x + x, corner.y + y))] = true;
      }
      this.open = open;
      this.seen = Array(open.length).fill(false);
      this.marks = [];
      this.start = start;
      const far = this.reach(start), d = p => far.get(index(p));
      const farthest = [...cells].sort((a, b) => d(b) - d(a) || b.y - a.y || b.x - a.x);
      const stairs = farthest[dice.below(3)];
      this.stairs = stairs;

      let id = 0;
      const add = (kind, p) => { id += 1; this.marks.push({ id, at: p, kind, hidden: false }); };
      if (guarded) add(guarded, stairs);
      add({ k: 'stairs' }, stairs);
      // Something waits on the way to the stairs; everything else is worth a detour.
      const way = this.route(start, stairs) ?? [];
      const onWay = dice.shuffled(way.filter(p => isCell(p) && !same(p, stairs) && d(p) >= 3));
      const off = dice.shuffled(cells.filter(p => !way.some(w => same(w, p)) && !same(p, start) && d(p) >= 2));
      for (const kind of kinds(true)) { const p = onWay.pop() ?? off.pop(); if (p) add(kind, p); }
      for (const kind of kinds(false)) { const p = off.pop() ?? onWay.pop(); if (p) add(kind, p); }
    }
    static from(o) { return Object.assign(Object.create(Floor.prototype), o); }
    clone() { return Floor.from({ ...this, seen: [...this.seen], marks: [...this.marks] }); }

    isOpen(p) { return holds(p) && this.open[index(p)]; }
    isSeen(p) { return holds(p) && this.seen[index(p)]; }
    /** The mark the lamplighter would meet on a tile. A guard is met before whatever it guards. */
    mark(p) { return this.marks.find(m => same(m.at, p)) ?? null; }
    get visibleMarks() { return this.marks.filter(m => !m.hidden && this.isSeen(m.at)); }

    /** Steps from a tile to every tile that can be walked to, up to a distance. Keyed by tile index. */
    reach(from, limit = Infinity, through = () => true) {
      const far = new Map([[index(from), 0]]);
      let edge = [from], steps = 0;
      while (edge.length && steps < limit) {
        steps += 1;
        edge = edge.flatMap(Point.beside).filter(p => {
          if (!this.isOpen(p) || far.has(index(p)) || !through(p)) return false;
          far.set(index(p), steps); return true;
        });
      }
      return far;
    }
    /** The shortest walk over seen tiles, going round anything standing in the way. Leaves out the first tile. */
    path(from, to) {
      if (same(from, to) || !this.isOpen(to) || !this.isSeen(to)) return null;
      const blocked = new Set(this.visibleMarks.map(m => index(m.at)));
      return this.route(from, to, p => this.isSeen(p) && (same(p, to) || !blocked.has(index(p))));
    }
    /** The way to the nearest tile with something still dark beside it, or null. */
    wayOn(from) {
      let best = null;
      const marks = this.visibleMarks;
      for (let i = 0; i < width * height; i++) {
        const p = at(i);
        if (same(p, from) || !this.isOpen(p) || !this.isSeen(p) || !Point.beside(p).some(q => this.isOpen(q) && !this.isSeen(q)) || marks.some(m => same(m.at, p))) continue;
        const path = this.path(from, p);
        if (path && (!best || path.length < best.length)) best = path;
      }
      return best;
    }
    route(from, to, through) {
      const far = this.reach(from, Infinity, through);
      let d = far.get(index(to));
      if (d === undefined) return null;
      const path = [to];
      while (d > 1) { d -= 1; path.push(Point.beside(path.at(-1)).find(p => holds(p) && far.get(index(p)) === d)); }
      return path.reverse();
    }
    /** Lights the tiles near a point, and the walls beside them. Returns the marks that came into view. */
    light(p, radius) {
      const before = new Set(this.visibleMarks.map(m => m.id));
      for (const i of this.reach(p, radius).keys()) {
        const near = at(i);
        for (let y = near.y - 1; y <= near.y + 1; y++) for (let x = near.x - 1; x <= near.x + 1; x++) {
          const q = Point(x, y);
          if (holds(q) && (same(q, near) || !this.isOpen(q))) this.seen[index(q)] = true;
        }
      }
      return this.visibleMarks.filter(m => !before.has(m.id));
    }
    lightAll() { this.seen = this.seen.map(() => true); }
    /** Shows the villains, the lamp and the stairs without the walk between. */
    hear() { for (const m of this.marks) if (!m.hidden && ['foes', 'lamp', 'stairs'].includes(m.kind.k)) this.seen[index(m.at)] = true; }
    hide(kind, dice) {
      const taken = new Set(this.marks.map(m => index(m.at)));
      const free = [...this.reach(this.start)].filter(([i, d]) => d >= 4 && !taken.has(i)).map(([i]) => i).sort((a, b) => a - b).map(at);
      if (!free.length) return;
      this.marks.push({ id: Math.max(0, ...this.marks.map(m => m.id)) + 1, at: dice.pick(free), kind, hidden: true });
    }
  }
  Floor.width = width; Floor.height = height;
  Object.assign(U, { Mark, Floor });
})(globalThis.Undercroft ??= {});
