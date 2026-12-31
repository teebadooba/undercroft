// Port of Player.swift: plays whole runs by itself, for balancing and for tests. The page does not load it.
(function (U) {
  'use strict';
  const { Point, Floor, Mark, Run, Fight, Foe, Skill, Relic, Item, Check } = U;
  const M = (1n << 64n) - 1n;
  class SystemRandom {
    constructor(seed) { this.s = ((BigInt(seed) * 0x9E3779B97F4A7C15n) & M) | 1n; }
    next() { let s = this.s; s ^= (s << 13n) & M; s ^= s >> 7n; s ^= (s << 17n) & M; this.s = s; return Number(s >> 11n) / 9007199254740992; }
  }
  const firstMax = (list, f) => list.reduce((a, b) => f(a) < f(b) ? b : a);
  const firstMin = (list, f) => list.reduce((a, b) => f(b) < f(a) ? b : a);

  class Player {
    static Hands = { poor: { miss: 0.4, good: 0.48, careless: 0.35 }, average: { miss: 0.18, good: 0.56, careless: 0.22 }, skilled: { miss: 0.05, good: 0.42, careless: 0.05 } };
    constructor(hands, seed) { this.hands = hands; this.luck = new SystemRandom(seed); }
    tap() { const r = this.luck.next(), { miss, good } = this.hands; return r < miss ? 'miss' : r < miss + good ? 'good' : 'perfect'; }
    any(list) { return list[Math.trunc(this.luck.next() * list.length)]; }

    /** Plays one step of whatever is on screen. */
    act(run) {
      switch (run.stage) {
        case 'map': this.walk(run); break;
        case 'fight': this.fight(run); break;
        case 'check': this.check(run); break;
        case 'reward': this.choose(run); break;
      }
    }
    finish(run, limit = 20000) { let n = 0; while (run.stage !== 'over' && n < limit) { this.act(run); n += 1; } return n; }

    walk(run) {
      const f = run.floor;
      if (run.hp * 5 < run.maxHp * 3) { const i = run.items.findIndex(x => ['loaf', 'tonic', 'linen'].includes(x)); if (i >= 0 && run.canUseItem(i)) { run.useOnMap(i); return; } }
      if (run.oil < 12) { const i = run.items.indexOf('flask'); if (i >= 0) { run.useOnMap(i); return; } }
      const weary = run.hp * 10 < run.maxHp * 4, spots = [], marks = f.visibleMarks;
      for (const m of marks) {
        if (m.kind.k === 'stairs' || (Mark.isFoe(m) && Point.same(m.at, f.stairs))) continue;
        const path = f.path(run.at, m.at);
        if (!path) continue;
        let cost = path.length;
        if (Mark.isFoe(m)) cost += weary ? 60 : 8;
        if (m.kind.k === 'lamp') cost -= weary ? 20 : 4;
        spots.push([m.at, cost]);
      }
      for (let y = 0; y < Floor.height; y++) for (let x = 0; x < Floor.width; x++) {
        const p = Point(x, y);
        if (Point.same(p, run.at) || !f.isOpen(p) || !f.isSeen(p) || !Point.beside(p).some(q => f.isOpen(q) && !f.isSeen(q)) || marks.some(m => Point.same(m.at, p))) continue;
        const path = f.path(run.at, p);
        if (path) spots.push([p, path.length + 3]);
      }
      // Go down when the oil is running out or there is nothing left worth the walk.
      const done = run.oil < 22 || spots.every(s => s[1] > 45);
      if (f.isSeen(f.stairs) && done) { const path = f.path(run.at, f.stairs); if (path) { this.follow(path, run); return; } }
      if (run.canDescend && done) { run.descend(); return; }
      const path = spots.length ? f.path(run.at, firstMin(spots, s => s[1])[0]) : null;
      if (!path) {
        // Everything left is behind something: walk into the nearest thing.
        const ways = marks.filter(m => !Point.same(m.at, run.at)).map(m => f.path(run.at, m.at)).filter(Boolean);
        if (ways.length) this.follow(firstMin(ways, w => w.length), run); else run.descend();
        return;
      }
      this.follow(path, run);
    }
    follow(path, run) { for (const p of path) if (run.step(p) || run.stage !== 'map') return; }

    check(run) {
      const state = run.check;
      if (!state) return;
      if (state.result) { run.finishCheck(); return; }
      const ways = Check.find(state.id).ways, close = run.oil > 35;
      const open = ways.map((_, i) => i).filter(i => run.canTry(ways[i], close));
      const bold = open.filter(i => run.odds(ways[i], close) >= (run.hp * 2 > run.maxHp ? 0.5 : 0.75) && (ways[i].oil === 0 || run.oil > 40));
      run.attempt(!bold.length ? open.at(-1) : this.luck.next() < 0.8 ? bold[0] : this.any(bold), close);
    }
    choose(run) {
      const reward = run.rewards[0];
      if (!reward) return;
      const known = run.skills.map(s => Skill.find(s.id));
      const worth = o => {
        switch (o.k) {
          case 'rest': return run.hp * 10 < run.maxHp * 7 ? 9 : 0;
          case 'practise': return Skill.find(o.id).isAttack ? 5 : 4;
          case 'relic': return Relic.find(o.id).rarity + (Relic.find(o.id).stats.damage !== undefined ? 2 : 0) + 4;
          case 'item': return 3;
          case 'skill': {
            const s = Skill.find(o.id), same = known.filter(k => k.school === s.school).length, attacks = known.filter(k => k.isAttack).length;
            return (run.level(o.id) > 0 ? 6 : 3) + same + (s.isAttack && attacks < 3 ? 2 : 0) + (run.skills.length >= Run.slots && run.level(o.id) === 0 ? -4 : 0);
          }
        }
      };
      const pick = this.luck.next() < this.hands.careless ? this.any(reward.offers) : firstMax(reward.offers, worth);
      if (!run.needsRoom(pick)) { run.take(pick); return; }
      if (pick.k !== 'skill') { run.skip(); return; }
      // Make room only for something that fits better than the odd one out.
      const school = Skill.find(pick.id).school, odd = run.skills.findIndex((s, i) => known[i].school !== school && s.level === 1);
      if (odd >= 0 && known.some(k => k.school === school)) run.take(pick, odd); else run.skip();
    }

    fight(run) {
      if (run.fight.swing) { run.land(this.tap()); return; }
      if (run.fight.blow) { run.block(this.tap()); return; }
      run.takeMoments();
      const m = this.plan(run);
      if (!m) run.endTurn(); else if (m.skill) run.use(m.skill, m.target); else run.useItem(m.item, m.target);
    }
    /** The next choice in a fight, or null to end the turn. Split out of `fight` so the page test can press the matching key. */
    plan(run) {
      const moves = [], up = Fight.standing(run.fight);
      for (const s of [Skill.strike, Skill.guardUp, ...run.skills.map(k => Skill.find(k.id))]) {
        if (!run.canUse(s)) continue;
        if (s.target === 'one') for (const e of up) moves.push({ skill: s, target: e.id }); else moves.push({ skill: s, target: null });
      }
      const hard = run.fight.foes.some(e => e.elite || Foe.villain(e).isBoss) || run.hp * 2 < run.maxHp;
      if (hard) run.items.forEach((id, i) => {
        if (!run.canUseItem(i)) return;
        if (Item.find(id).needsTarget) for (const e of up) moves.push({ item: i, target: e.id }); else moves.push({ item: i, target: null });
      });
      const doing = m => {
        const r = run.clone();
        if (m.skill) { r.use(m.skill, m.target); while (r.stage === 'fight' && r.fight.swing) r.land('good'); } else r.useItem(m.item, m.target);
        return r;
      };
      const now = this.worth(run);
      let best = null, most = 0;
      for (const m of moves) {
        let gain = this.worth(doing(m)) - now;
        if (m.skill) gain /= Math.max(1, m.skill.cost); else gain -= 9;
        if (gain > 0.5 && gain > most) { best = m; most = gain; }
      }
      if (best && this.luck.next() < this.hands.careless) best = this.any(moves);
      return best;
    }
    /** How good a fight looks from here, in rough points of health. */
    worth(run) {
      if (run.stage !== 'fight') return run.stage === 'over' ? (run.won ? 1000 : -1000) : 500 + run.hp;
      const f = run.fight;
      let foes = 0, coming = 0;
      for (const e of Fight.standing(f)) {
        const next = Foe.next(e), burning = Math.min(e.hp, Math.trunc(e.burn * (e.burn + 1) / 2));
        foes += 7 + e.hp - 0.75 * burning + (e.broken ? -6 : 1.2 * e.poise) - (e.exposed > 1 ? 4 : 0);
        if (!e.broken && e.burn < e.hp && next.kind === 'attack') coming += run.incoming(e) * next.hits * (next.heavy ? 1 : 0.7);
      }
      coming *= Math.max(0.2, 1 - 0.45 * f.evade);
      const taken = Math.max(0, coming - f.ward), fear = run.hp - taken < 12 ? 2.6 : 1.3;
      return run.hp * 1.5 - foes - taken * fear - f.burn * f.burn / 2 + (f.echo ? 5 : 0) + f.stoke * 4 + f.nextHit / 12 + f.effort * 5 + run.oil * 0.08;
    }
  }
  U.Player = Player;
})(globalThis.Undercroft ??= {});
