// Port of Core.swift. These are plain scripts, not ES modules, so index.html also works opened straight from disk.
(function (U) {
  'use strict';
  const Point = (x, y) => ({ x, y });
  Point.same = (a, b) => a.x === b.x && a.y === b.y;
  /** Steps between two tiles, walking in four directions. */
  Point.steps = (a, b) => Math.abs(a.x - b.x) + Math.abs(a.y - b.y);
  Point.beside = p => [Point(p.x, p.y - 1), Point(p.x + 1, p.y), Point(p.x, p.y + 1), Point(p.x - 1, p.y)];

  /** Seeded dice (mulberry32). The same seed and the same choices always give the same run. */
  class Dice {
    constructor(seed) { this.state = seed >>> 0; this.next(); }
    static from(o) { const d = Object.create(Dice.prototype); d.state = o.state >>> 0; return d; }
    next() {
      this.state = (this.state + 0x6D2B79F5) >>> 0;
      let t = this.state;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    }
    below(n) { return Math.trunc(this.next() * n); }
    between(a, b) { return a + this.below(b - a + 1); }
    chance(p) { return this.next() < p; }
    pick(list, weight) {
      if (!weight) return list[this.below(list.length)];
      let r = this.below(Math.max(1, list.reduce((n, x) => n + weight(x), 0)));
      for (const item of list) { r -= weight(item); if (r < 0) return item; }
      return list[list.length - 1];
    }
    shuffled(list) {
      const out = [...list];
      for (let i = out.length - 1; i > 0; i--) { const j = this.below(i + 1); [out[i], out[j]] = [out[j], out[i]]; }
      return out;
    }
  }
  const Tempo = { quick: 0.75, steady: 1.05, slow: 1.5 };
  const whole = n => Math.floor(n + 0.5);
  const capped = s => s.slice(0, 1).toUpperCase() + s.slice(1);
  const count = (n, word) => `${n} ${word}` + (n === 1 ? '' : 's');
  Object.assign(U, { Point, Dice, Tempo, whole, capped, count });
})(globalThis.Undercroft ??= {});
