// Port of Fight.swift. A foe and a fight are plain data; the rules are added to Run.
(function (U) {
  'use strict';
  const { Run, Villain, Skill, Item, Relic, whole } = U;

  const Fight = () => ({
    foes: [], turn: 0, effort: 0, ward: 0, burn: 0, weak: 0, exposed: 0, evade: 0, nextHit: 0, stoke: 0, echo: false,
    /** Turns until a skill is ready again. */ waits: {},
    /** { skill, level, target, left, of }: a skill part way through its hits. */ swing: null,
    /** { foe, left, of }: a blow waiting for a block. */ blow: null,
    queue: [], exposedAtStart: 0, effortNext: 0, played: 0, bellUsed: false, struck: false, foesTurn: false, hurtHere: false, nextID: 0, moments: [],
  });
  Fight.clone = f => ({ ...f, foes: f.foes.map(e => ({ ...e })), waits: { ...f.waits }, swing: f.swing && { ...f.swing }, blow: f.blow && { ...f.blow }, queue: [...f.queue], moments: [...f.moments] });
  Fight.standing = f => f.foes.filter(e => e.hp > 0);
  Fight.isYours = f => !f.swing && !f.foesTurn && f.foes.some(e => e.hp > 0);
  Fight.foe = (f, id) => f.foes.find(e => e.id === id) ?? null;

  const Foe = {
    villain: e => Villain.find(e.kind),
    name: e => (e.elite ? 'Hardened ' : '') + Villain.find(e.kind).name,
    isUp: e => e.hp > 0,
    /** What it will do next. Broken footing costs it this move. */
    next(e) { const v = Villain.find(e.kind), m = e.angry ? v.angry : v.moves; return m[e.step % m.length]; },
  };
  const Timing = { hit: { miss: 1, good: 1.25, perfect: 1.5 }, block: { miss: 1, good: 0.65, perfect: 0.35 } };

  const rules = {
    // Starting
    startFight(kind) {
      if (kind.k !== 'foes') return;
      this.stage = 'fight';
      this.fight = Fight();
      kind.ids.forEach((id, i) => {
        this.addFoe(id, kind.elite);
        // Two of a kind take turns at being dangerous.
        this.fight.foes[i].step = kind.ids.slice(0, i).filter(x => x === id).length;
      });
      this.fire('fightStart');
      this.startTurn();
    },
    addFoe(kind, elite) {
      const v = Villain.find(kind), { depth, fight } = this;
      const hp = whole(v.hp * (elite ? 1.6 : 1) * (depth >= 1 ? 1.12 : 1));
      const power = (elite ? 1.2 : 1) * (depth >= 8 ? 1.22 : depth >= 2 ? 1.12 : 1) * (this.isDark ? 1.2 : 1);
      const poise = v.poise + (elite ? 1 : 0) + (depth >= 8 ? 2 : 0);
      fight.foes.push({ id: fight.nextID, kind, elite, maxHp: hp, maxPoise: poise, power, hp, poise, ward: 0, burn: 0, weak: 0, exposed: 0, might: 0, broken: false, angry: false, step: 0, breaks: 0 });
      fight.nextID += 1;
    },
    startTurn() {
      const f = this.fight;
      f.turn += 1;
      f.foesTurn = false;
      if (f.turn > 1) f.ward = this.has('keepWard') ? Math.trunc(f.ward / 2) : 0;
      f.effort = Math.max(0, 3 + this.stat('maxEffort') + f.effortNext) + (f.turn === 1 ? f.effort : 0);
      f.effortNext = 0;
      f.bellUsed = false;
      for (const id of Object.keys(f.waits)) { if (f.waits[id] > 1) f.waits[id] -= 1; else delete f.waits[id]; }
      if (f.turn > 1) this.tell({ k: 'yourTurn' });
      if (f.burn > 0) {
        this.wound(f.burn, { k: 'burned', n: f.burn });
        f.burn -= 1;
        if (this.stage === 'over') return;
      }
      this.fire('turnStart');
      this.finishIfWon();
    },

    // Numbers
    damageShown(skill) { return whole(this.plainDamage(skill, Math.max(1, this.level(skill.id)), null)); },
    /** What a hit would do to a foe with a plain tap. */
    damage(skill, foe) { return whole(this.plainDamage(skill, Math.max(1, this.level(skill.id)), foe)); },
    plainDamage(skill, level, foe) {
      const i = level - 1, trick = skill.trick, fight = this.fight;
      let base = skill.damage[i] + (skill.id === 'strike' ? this.stat('strike') : 0);
      let brokenBy = 1.5 + this.stat('broken') / 100;
      if (foe) {
        switch (trick?.k) {
          case 'burnHits': base = foe.burn * trick.v[i]; break;
          case 'eatBurn': base = foe.burn * 3; break;
          case 'tripleIfBroken': brokenBy = Math.max(3, brokenBy); break;
          case 'halfAgainIfBroken': brokenBy *= 1.5; break;
          case 'doubleIfFresh': if (foe.hp === foe.maxHp) base *= 2; break;
        }
      }
      if (!(base > 0)) return 0;
      let more = this.stat('damage') + 6 * this.rank('hits') + fight.nextHit;
      if (skill.school) more += this.stat('school-' + skill.school);
      if (skill.cost >= 2) more += this.stat('heavy');
      if (this.has('firstBlow') && !fight.struck) more += 100;
      base *= Math.max(0.2, 1 + more / 100);
      if (fight.weak > 0) base *= 0.75;
      if (foe) {
        if (foe.exposed > 0) base *= 1.5 + this.stat('exposed') / 100;
        if (foe.broken) base *= brokenBy;
      }
      return base;
    },
    /** What each hit of a foe's next move would do, before ward and blocking. */
    incoming(foe) {
      const move = Foe.next(foe);
      if (!(move.damage > 0)) return 0;
      let n = move.damage * foe.power + foe.might;
      if (foe.weak > 0) n *= 0.75;
      if (this.fight.exposed > 0) n *= 1.5;
      return whole(n);
    },
    oilCost(s) { return this.has('freeOil') ? 0 : s.oil; },
    canUse(s) { return this.stage === 'fight' && Fight.isYours(this.fight) && this.fight.effort >= s.cost && !this.fight.waits[s.id] && this.oil >= this.oilCost(s); },
    get look() { return { hp: Math.max(0, this.hp), ward: this.fight.ward, effort: this.fight.effort, foes: this.fight.foes.map(e => ({ ...e })) }; },
    tell(beat) { this.fight.moments.push({ beat, look: this.look }); },
    /** What has happened since this was last asked, oldest first. */
    takeMoments() { const m = this.fight.moments; this.fight.moments = []; return m; },
    /** A target that is still up, or the first foe standing. */
    aimed(target) { const up = Fight.standing(this.fight); return up.some(e => e.id === target) ? target : up[0]?.id ?? null; },

    // Your turn
    /** Starts a skill. One that hits then waits for `land`, once a hit. */
    use(skill, on = null) {
      if (!this.canUse(skill) || !(this.level(skill.id) > 0 || !skill.school)) return;
      const target = skill.target === 'one' ? this.aimed(on) : null, f = this.fight;
      f.effort -= skill.cost;
      this.addOil(-this.oilCost(skill));
      if (skill.wait > 0) f.waits[skill.id] = skill.wait;
      f.played += 1;
      if (f.played % 4 === 0) this.fire('fourthSkill');
      if (skill.school === 'bell' && !f.bellUsed) { f.bellUsed = true; if (this.has('bellRefund')) this.gainEffort(1); }
      const passes = f.echo ? 2 : 1, level = Math.max(1, this.level(skill.id));
      f.echo = false;
      if (skill.isAttack) f.swing = { skill: skill.id, level, target, left: skill.hits * passes, of: skill.hits * passes };
      else {
        for (let n = 0; n < passes; n++) this.apply(skill, level, target);
        this.finishIfWon();
      }
    },
    /** Lands the next hit of the skill in progress. */
    land(timing) {
      const f = this.fight;
      if (this.stage !== 'fight' || !f.swing) return;
      const swing = { ...f.swing }, skill = Skill.find(swing.skill);
      // The rest of a flurry goes to whoever is still up.
      const aimed = this.aimed(swing.target);
      for (const id of skill.target === 'all' ? Fight.standing(f).map(e => e.id) : aimed === null ? [] : [aimed]) this.hitFoe(skill, swing.level, id, timing);
      if (timing === 'perfect') { this.tally.perfectHits += 1; this.fire('perfectHit'); }
      swing.left -= 1;
      f.swing = swing.left > 0 && Fight.standing(f).length ? swing : null;
      if ((swing.of - swing.left) % skill.hits === 0 || !f.swing) this.apply(skill, swing.level, aimed);
      if (!f.swing) { f.nextHit = 0; f.struck = true; }
      this.finishIfWon();
    },
    hitFoe(skill, level, id, timing) {
      const foe = Fight.foe(this.fight, id), lv = level - 1;
      let times = Timing.hit[timing];
      if (timing === 'perfect' && skill.trick?.k === 'sharpTiming') times = 2.25;
      const amount = whole(this.plainDamage(skill, level, foe) * times);
      if (skill.trick?.k === 'eatBurn') foe.burn = 0;
      this.strike(id, amount, timing);
      if (!Foe.isUp(foe)) return;
      this.shake(id, skill.poise[lv] + this.stat('poise'));
      this.ignite(id, skill.burn[lv]);
      foe.weak = Math.max(foe.weak, skill.weak[lv]);
      foe.exposed = Math.max(foe.exposed, skill.exposed[lv]);
    },
    /** The parts of a skill that are not hits. */
    apply(skill, level, target) {
      const i = level - 1, f = this.fight, trick = skill.trick, n = trick?.v;
      if (skill.ward[i] > 0) this.gainWard(skill.ward[i] + (skill.id === 'guard' ? this.stat('guardWard') : 0));
      if (skill.heal[i] > 0) this.recover(skill.heal[i]);
      if (!skill.isAttack) {
        const who = skill.target === 'all' ? Fight.standing(f).map(e => e.id) : skill.target === 'one' && target !== null ? [target] : [];
        for (const id of who) {
          const foe = Fight.foe(f, id);
          this.ignite(id, skill.burn[i]);
          if (trick?.k === 'doubleBurn') foe.burn *= 2;
          foe.weak = Math.max(foe.weak, skill.weak[i]);
        }
      }
      if (skill.id === 'guard') this.fire('guarded');
      switch (trick?.k) {
        case 'eatBurn': this.recover(n + 2 * i); break;
        case 'stoke': f.stoke += n[i]; break;
        case 'echo': f.echo = true; break;
        case 'effort': this.gainEffort(n[i]); break;
        case 'effortNextTurn': f.effortNext += n; break;
        case 'evade': f.evade += n[i]; break;
        case 'nextHit': f.nextHit = Math.max(f.nextHit, n[i]); break;
        case 'oil': this.addOil(n[i]); this.tell({ k: 'oil', n: n[i] }); break;
        case 'cleanse': this.shed(); break;
      }
    },
    useItem(i, on = null) {
      if (this.stage !== 'fight' || !this.canUseItem(i)) return;
      const { k, v: n } = Item.find(this.items[i]).use, f = this.fight, all = Fight.standing(f), aimed = Fight.foe(f, this.aimed(on));
      this.spend(i);
      switch (k) {
        case 'heal': this.recover(n); break;
        case 'cleanse': this.recover(n); this.shed(); break;
        case 'oil': this.addOil(n); this.tell({ k: 'oil', n }); break;
        case 'burnAll': for (const e of all) this.ignite(e.id, n); break;
        case 'hurt': this.strike(aimed.id, n, null); break;
        case 'weakAll': for (const e of all) e.weak = Math.max(n, e.weak); break;
        case 'poiseAll': for (const e of all) this.shake(e.id, n); break;
        case 'expose': aimed.exposed = Math.max(n, aimed.exposed); break;
        case 'ward': this.gainWard(n); break;
        case 'evade': f.evade += n; break;
      }
      this.finishIfWon();
    },

    // The villains' turn
    /** Hands the turn over. Each blow then waits for `block`. */
    endTurn() {
      const f = this.fight;
      if (this.stage !== 'fight' || !Fight.isYours(f)) return;
      f.foesTurn = true;
      f.weak = Math.max(0, f.weak - 1);
      f.exposedAtStart = f.exposed;
      f.queue = Fight.standing(f).map(e => e.id);
      this.carryOn();
    },
    /** Lets villains act until a blow needs blocking or the turn is over. */
    carryOn() {
      const f = this.fight;
      while (this.stage === 'fight' && !f.blow) {
        if (!f.queue.length) {
          if (f.exposed > 0 && f.exposed === f.exposedAtStart) f.exposed -= 1;
          this.startTurn();
          return;
        }
        const id = f.queue.shift(), foe = Fight.foe(f, id);
        if (!Foe.isUp(foe)) continue;
        foe.ward = 0;
        if (foe.burn > 0) {
          const n = foe.burn;
          this.tally.burned += Math.min(n, foe.hp);
          foe.burn -= 1;
          this.woundFoe(id, n, { k: 'foeBurned', id, n });
          if (this.stage !== 'fight') return;
          if (!Foe.isUp(foe)) { this.finishIfWon(); continue; }
          // Being on fire is hard on the footing too.
          this.shake(id, 2);
        }
        if (foe.broken) {
          foe.broken = false;
          foe.breaks += 1;
          foe.poise = foe.maxPoise + foe.breaks;
          this.tell({ k: 'foeUp', id });
          this.rest(id);
          continue;
        }
        this.tell({ k: 'foeActs', id });
        const move = Foe.next(foe);
        switch (move.kind) {
          case 'attack': f.blow = { foe: id, left: move.hits, of: move.hits }; this.dodge(); break;
          case 'brace': foe.ward += move.ward; this.tell({ k: 'foeShielded', id }); this.rest(id); break;
          case 'mend': foe.hp = Math.min(foe.maxHp, foe.hp + move.heal); this.rest(id); break;
          case 'rouse':
            foe.might += move.might;
            if (move.exposed > 0) f.exposed = Math.max(f.exposed, move.exposed);
            this.rest(id);
            break;
          case 'call':
            if (Fight.standing(f).length < 3) { this.addFoe(move.calls, false); this.tell({ k: 'joined', id: f.foes.at(-1).id }); }
            this.rest(id);
            break;
          default: this.rest(id);
        }
      }
    },
    /** A sidestep needs no tap: the blow simply misses. */
    dodge() { const f = this.fight; while (f.evade > 0 && f.blow) { f.evade -= 1; this.tell({ k: 'evaded' }); this.usedBlow(); } },
    usedBlow() {
      const f = this.fight;
      f.blow.left -= 1;
      if (f.blow.left === 0) { const id = f.blow.foe; f.blow = null; this.rest(id); }
    },
    /** Ends a villain's action. */
    rest(id) {
      const foe = Fight.foe(this.fight, id);
      foe.step += 1;
      foe.weak = Math.max(0, foe.weak - 1);
      foe.exposed = Math.max(0, foe.exposed - 1);
    },
    /** Meets the blow on its way. */
    block(timing) {
      const f = this.fight;
      if (this.stage !== 'fight' || !f.blow) return;
      const from = f.blow.foe, foe = Fight.foe(f, from), move = Foe.next(foe);
      let amount = this.incoming(foe);
      if (!move.heavy) amount *= Timing.block[timing];
      const n = whole(amount), held = Math.min(f.ward, n);
      f.ward -= held;
      if (n > held) this.wound(n - held, { k: 'hurt', n: n - held, timing }); else this.tell({ k: 'blocked', timing });
      if (this.stage === 'over') return;
      if (timing !== 'perfect') {
        f.weak = Math.max(f.weak, move.weak);
        f.exposed = Math.max(f.exposed, move.exposed);
        f.burn += move.burn;
        if (move.oil > 0) { this.addOil(-move.oil); this.tell({ k: 'oil', n: -move.oil }); }
      } else {
        this.tally.perfectBlocks += 1;
        this.fire('perfectBlock', from);
      }
      if (this.stage !== 'fight') return;
      // The answer to a perfect block may have ended the blow already.
      if (!Foe.isUp(foe)) f.blow = null;
      if (f.blow) { this.usedBlow(); this.dodge(); }
      this.finishIfWon();
      if (this.stage === 'fight') this.carryOn();
    },

    // Shared parts
    strike(id, amount, timing) {
      const foe = Fight.foe(this.fight, id), held = Math.min(foe.ward, amount);
      foe.ward -= held;
      this.tally.bestHit = Math.max(this.tally.bestHit, amount);
      this.woundFoe(id, amount - held, amount > held || amount === 0 ? { k: 'foeHurt', id, n: amount - held, timing } : { k: 'foeShielded', id });
    },
    woundFoe(id, n, beat) {
      const f = this.fight, foe = Fight.foe(f, id);
      if (!Foe.isUp(foe)) return;
      foe.hp = Math.max(0, foe.hp - n);
      this.tell(beat);
      const v = Foe.villain(foe);
      if (foe.hp === 0) {
        this.tally.kills += 1;
        this.earn(v.isBoss ? 0 : v.size);
        this.tell({ k: 'foeDown', id });
        if (this.has('burnSpreads') && foe.burn > 0) for (const other of Fight.standing(f)) other.burn += foe.burn;
        this.fire('kill');
      } else if (v.isBoss && !foe.angry && foe.hp * 4 <= foe.maxHp * (this.depth >= 7 ? 3 : 2)) {
        foe.angry = true;
        foe.step = 0;
        // A new temper does not finish an old blow.
        if (f.blow?.foe === id) f.blow = null;
        this.tell({ k: 'foeAngry', id });
      }
    },
    shake(id, n) {
      const foe = Fight.foe(this.fight, id);
      if (!(n > 0) || !Foe.isUp(foe) || foe.broken) return;
      foe.poise = Math.max(0, foe.poise - n);
      if (foe.poise !== 0) return;
      foe.broken = true;
      this.tally.broken += 1;
      this.tell({ k: 'foeBroken', id });
      this.fire('footingBroken');
    },
    ignite(id, n) {
      const foe = Fight.foe(this.fight, id);
      if (!(n > 0) || !foe || !Foe.isUp(foe)) return;
      foe.burn += n + this.fight.stoke + this.stat('burn');
    },
    wound(n, beat) {
      if (!(n > 0)) return;
      const f = this.fight;
      f.hurtHere = true;
      this.hp -= n;
      this.tell(beat);
      if (this.hp > 0) return;
      if (this.surviveOnce()) this.tell({ k: 'saved' });
      else {
        const by = f.blow && Foe.name(Fight.foe(f, f.blow.foe));
        f.blow = null;
        this.end(false, by ?? 'Your own burning coat');
      }
    },
    gainWard(n) { if (n > 0) { this.fight.ward += n; this.tell({ k: 'warded', n }); } },
    gainEffort(n) { this.fight.effort += n; this.tell({ k: 'effort', n }); },
    recover(n) { const was = this.hp; this.heal(n); if (this.hp > was) this.tell({ k: 'healed', n: this.hp - was }); },
    shed() { this.fight.burn = 0; this.fight.weak = 0; this.fight.exposed = 0; },
    /** Lets every relic that cares about a moment do its part. */
    fire(when, foe = null) {
      for (const id of [...this.relics]) for (const [on, { k, v: n }] of Relic.find(id).rules) {
        if (on !== when) continue;
        const up = Fight.standing(this.fight);
        switch (k) {
          case 'ward': this.gainWard(n); break;
          case 'heal': this.recover(n); break;
          case 'effort': this.gainEffort(n); break;
          case 'oil': this.addOil(n); break;
          case 'hurtAll': for (const e of up) this.strike(e.id, n, null); break;
          case 'hurtIt': if (foe !== null) this.strike(foe, n, null); break;
          case 'burnOne': if (up.length) this.ignite(up.reduce((a, b) => a.hp < b.hp ? b : a).id, n); break;
        }
      }
    },
    finishIfWon() {
      const f = this.fight;
      if (this.stage !== 'fight' || Fight.standing(f).length) return;
      f.swing = null; f.blow = null;
      this.tally.fights += 1;
      this.tally.turns += f.turn;
      if (!f.hurtHere) this.tally.untouched += 1;
      this.fire('fightWon');
      this.collect(f.foes.some(e => e.elite), f.foes.some(e => Foe.villain(e).isBoss));
    },
  };
  Object.defineProperties(Run.prototype, Object.fromEntries(Object.entries(Object.getOwnPropertyDescriptors(rules)).map(([k, d]) => [k, { ...d, enumerable: false }])));
  Object.assign(U, { Fight, Foe, Timing });
})(globalThis.Undercroft ??= {});
