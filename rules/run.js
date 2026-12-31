// Port of Run.swift. Fight.swift is added to the same class by fight.js.
(function (U) {
  'use strict';
  const { Point, Dice, Floor, Mark, Kit, Ability, Skill, School, Relic, Item, Check, Region, Villain, Tally, whole } = U;
  const same = Point.same;
  /** A learned skill is { id, level }. */
  const Learned = (id, level = 1) => ({ id, level });

  /** A reward is { kind: { k, rare }, offers: [{ k, id }] }. */
  const Reward = {
    title: r => ({ skill: 'Learn a skill', relic: 'Keep one', item: 'You found something', practise: 'Practise a skill', lamp: 'The lamp is lit' })[r.kind.k],
    /** Rolling again only makes sense where the offers were rolled. */
    canReroll: r => r.kind.k === 'skill' || r.kind.k === 'relic',
  };
  const offer = (k, id) => id === undefined ? { k } : { k, id };
  /** A check in progress is { id, result: null | { way, die, bonus, passed } }. */
  const CheckState = {
    check: s => Check.find(s.id),
    outcome: s => s.result && (s.result.passed ? Check.find(s.id).ways[s.result.way].good : Check.find(s.id).ways[s.result.way].bad),
  };

  /** One descent, from the hatch to wherever it ends. All of it can be saved at any moment. */
  class Run {
    static slots = 5; static topLevel = 3; static lampOil = 5; static lampBonus = 3;

    constructor(profile, seed) {
      const kit = Kit.find(profile.has(profile.kit) ? profile.kit : 'hook');
      this.stage = 'map'; this.floorNumber = 0; this.hp = 0; this.oil = 0; this.grownHp = 0;
      this.skills = []; this.relics = []; this.items = []; this.embers = 0; this.tally = Tally(); this.fight = U.Fight();
      this.check = null; this.rewards = []; this.won = false; this.ending = ''; this.note = ''; this.revived = false; this.seenChecks = [];
      this.depth = Math.min(profile.depth, profile.deepest);
      this.kit = kit.id;
      this.id = seed;
      this.ranks = { ...profile.ranks };
      this.dice = new Dice(seed);
      this.abilities = { ...kit.abilities };
      for (const a of Ability.allCases) this.abilities[a] = (this.abilities[a] ?? 0) + profile.rank(a);
      this.rerolls = profile.rank('second');
      this.floor = new Floor(this.dice, () => [], null);
      this.at = this.floor.start;
      this.skills = kit.skills.map(id => Learned(id, profile.rank('drill') > 0 ? 2 : 1));
      this.items = [...kit.items];
      this.hp = this.maxHp; this.oil = this.maxOil;
      for (let i = 0; i < profile.rank('ready'); i++) if (this.items.length < this.pocket) this.items.push(this.dice.pick(Item.all).id);
      this.enterFloor(1);
      if (profile.rank('head') > 0) this.offer({ k: 'skill' });
      if (profile.rank('keepsake') > 0) this.offer({ k: 'relic', rare: false });
    }
    static from(o) { const r = Object.assign(Object.create(Run.prototype), o); r.dice = Dice.from(o.dice); r.floor = Floor.from(o.floor); return r; }
    /** Swift structs copy themselves; here it has to be asked for. */
    clone() {
      const r = Object.assign(Object.create(Run.prototype), this);
      r.dice = Dice.from(this.dice); r.floor = this.floor.clone(); r.fight = U.Fight.clone(this.fight);
      r.skills = this.skills.map(s => ({ ...s })); r.relics = [...this.relics]; r.items = [...this.items];
      r.abilities = { ...this.abilities }; r.tally = { ...this.tally }; r.seenChecks = [...this.seenChecks];
      r.check = this.check && { ...this.check }; r.rewards = this.rewards.map(w => ({ kind: w.kind, offers: [...w.offers] }));
      return r;
    }

    // Numbers
    stat(s) { return this.relics.reduce((n, id) => n + (Relic.find(id).stats[s] ?? 0), 0); }
    has(q) { return this.relics.some(id => Relic.find(id).quirk === q); }
    rank(id) { return this.ranks[id] ?? 0; }
    get maxHp() { return Math.max(10, 50 + 8 * this.rank('health') + this.grownHp + this.stat('maxHp')); }
    get maxOil() { return 70 + 10 * this.rank('oil') + this.stat('maxOil'); }
    get pocket() { return 3 + this.rank('pocket') + this.stat('pocket'); }
    get isDark() { return this.oil === 0; }
    get region() { return Region.at(this.floorNumber); }
    get isBossFloor() { return this.floorNumber % 3 === 0; }
    get sight() { return this.isDark ? 1 : 3; }
    get ringPace() { return this.depth >= 5 ? 0.85 : 1; }
    get ringWidth() { return 1 + this.stat('window') / 100; }
    level(id) { return this.skills.find(s => s.id === id)?.level ?? 0; }

    // The map
    enterFloor(n) {
      this.floorNumber = n;
      const region = Region.at(n), boss = Villain.all.find(v => v.region === region.id && v.isBoss);
      const elite = n % 3 === 2 || this.depth >= 4, d = this.dice;
      let checks = d.shuffled(Check.all.filter(c => c.region === region.id && !this.seenChecks.includes(c.id)));
      if (checks.length < 3) checks = checks.concat(d.shuffled(Check.all.filter(c => c.region === region.id && this.seenChecks.includes(c.id))));
      const onWay = [this.group(d, false)];
      const off = [{ k: 'lamp' }, { k: 'chest' }, { k: 'check', id: checks[0].id }, { k: 'item', id: d.pick(Item.all).id }, { k: 'check', id: checks[1].id }];
      if (elite) off.push(this.group(d, true));
      if (!this.isBossFloor) off.push(this.group(d, false));
      this.floor = new Floor(d, on => on ? onWay : off, this.isBossFloor ? { k: 'foes', ids: [boss.id], elite: false } : null);
      if (d.chance(0.5)) this.floor.hide(d.chance(0.6) ? this.group(d, false, true) : { k: 'check', id: checks[2].id }, d);
      this.at = this.floor.start;
      this.note = Region.text(n);
      this.floor.light(this.at, this.sight);
      if (this.has('farHearing')) this.floor.hear();
    }
    /** Villains that fit the floor. A hardened one leads its group. */
    group(d, elite, small = false) {
      const region = Region.at(this.floorNumber).id, step = (this.floorNumber - 1) % 3;
      const pool = Villain.all.filter(v => v.region === region && !v.isBoss);
      if (elite) return { k: 'foes', ids: [d.pick(pool.filter(v => v.size >= 2 && v.id !== 'sleeper')).id], elite: true };
      let left = small ? 2 : this.floorNumber === 1 ? d.between(1, 2) : [3, 3, 4][step] - (region === 1 && step === 1 && d.chance(0.5) ? 1 : 0);
      const ids = [];
      while (left > 0 && ids.length < 3) {
        const v = d.pick(pool.filter(v => v.size <= left && !(ids.includes(v.id) && v.size > 1)));
        ids.push(v.id); left -= v.size;
      }
      return { k: 'foes', ids, elite: false };
    }
    /** Takes one step onto a neighbouring tile. Returns true if the walk should stop there. */
    step(p) {
      if (this.stage !== 'map' || Point.steps(this.at, p) !== 1 || !this.floor.isOpen(p)) return true;
      this.at = Point(p.x, p.y);
      this.tally.steps += 1;
      this.note = '';
      const hadLight = !this.isDark;
      this.oil = Math.max(0, this.oil - 1);
      if (hadLight && this.isDark) this.note = this.dice.pick(['The lamp goes out. Everything that was waiting stops waiting.', 'Dark. You hold up a hand and take it on trust.']);
      else if (this.oil === 15) this.note = this.dice.pick(['Your lamp coughs. Not long now.', 'You tilt the lamp to find the last of the oil.']);
      const fresh = this.floor.light(p, this.sight), mark = this.floor.mark(p);
      if (mark) { this.meet(mark); return true; }
      if (this.isDark && this.dice.chance(0.09)) {
        this.note = 'Something found you in the dark.';
        this.startFight(this.group(this.dice, false, true));
        return true;
      }
      return fresh.length > 0 || (hadLight && this.isDark);
    }
    meet(mark) {
      const clear = () => { this.floor.marks = this.floor.marks.filter(m => m.id !== mark.id); }, id = mark.kind.id;
      switch (mark.kind.k) {
        case 'foes': clear(); this.startFight(mark.kind); break;
        case 'check': clear(); this.seenChecks.push(id); this.check = { id, result: null }; this.stage = 'check'; break;
        case 'item': clear(); this.note = this.dice.pick(['Someone put this down meaning to come back.', 'Still good. You thank whoever it was.']); this.gainItem(id); break;
        case 'chest': clear(); this.offer(this.dice.chance(0.4) ? { k: 'relic', rare: false } : { k: 'item' }); break;
        case 'lamp':
          clear();
          this.tally.lamps += 1;
          this.earn(5);
          this.note = this.dice.pick(['The lamp catches. Somewhere above, a window turns gold.', 'Light, all at once, like being forgiven.', 'It lights on the first try. It had only wanted asking.']);
          this.addOil(this.depth >= 3 ? 15 : 30);
          this.offer({ k: 'lamp' });
          break;
        case 'stairs': this.note = 'The stairs go down. So does everything else here.'; break;
      }
    }
    get canDescend() { return this.stage === 'map' && same(this.at, this.floor.stairs) && this.floor.mark(this.at)?.kind.k === 'stairs' && this.floorNumber < Region.lastFloor; }
    descend() {
      if (!this.canDescend) return;
      this.earn(4);
      this.addOil(15);
      this.enterFloor(this.floorNumber + 1);
    }

    // Gains
    earn(n) { this.embers += whole(n * (1 + 0.15 * this.depth)); }
    addOil(n) { this.oil = Math.min(this.maxOil, Math.max(0, this.oil + n)); }
    heal(n) { this.hp = Math.min(this.maxHp, this.hp + n); }
    /** Puts an item in the pocket, or asks what to leave behind when it is full. */
    gainItem(id) { if (this.items.length < this.pocket) this.items.push(id); else { this.rewards.push({ kind: { k: 'item' }, offers: [offer('item', id)] }); this.stage = 'reward'; } }
    keep(id) {
      this.relics.push(id);
      const r = Relic.find(id), extra = r.stats.maxHp ?? 0;
      if (extra > 0) this.hp += extra;
      this.hp = Math.min(this.hp, this.maxHp);
      if (r.stats.maxOil !== undefined) this.addOil(r.stats.maxOil);
      if (r.quirk === 'farHearing') this.floor.hear();
    }

    // Rewards
    unlocked(kind, id, starter) { return starter || this.rank(kind + '-' + id) > 0; }
    /** Schools already leaned on come up more, so a run can grow into something. */
    lean(school) { return 2 + 3 * this.skills.filter(s => Skill.find(s.id).school === school).length; }
    get practisable() { return this.skills.filter(s => s.level < Run.topLevel); }
    offer(kind) {
      const size = 3 + this.stat('choices'), dice = this.dice;
      let offers = [];
      switch (kind.k) {
        case 'skill': {
          const pool = Skill.book.filter(s => this.level(s.id) < Run.topLevel && this.unlocked('skill', s.id, s.starter));
          let known = pool.filter(s => this.level(s.id) > 0), fresh = pool.filter(s => this.level(s.id) === 0);
          const leaning = Object.fromEntries(School.allCases.map(s => [s, this.lean(s)]));
          // Getting better at what you know stays as likely however many skills the Guild has taught you.
          while (offers.length < size) {
            const s = known.length && (!fresh.length || dice.chance(0.4)) ? dice.pick(known) : !fresh.length ? null : dice.pick(fresh, x => leaning[x.school]);
            if (!s) break;
            known = known.filter(x => x !== s); fresh = fresh.filter(x => x !== s);
            offers.push(offer('skill', s.id));
          }
          break;
        }
        case 'relic': {
          let pool = Relic.all.filter(r => !this.relics.includes(r.id) && this.unlocked('relic', r.id, r.starter));
          while (offers.length < size && pool.length) {
            const r = dice.pick(pool, x => [6, 5, 3][x.rarity - 1] + (kind.rare ? [-5, 2, 6][x.rarity - 1] : 0));
            pool = pool.filter(x => x !== r);
            offers.push(offer('relic', r.id));
          }
          break;
        }
        case 'item': offers = dice.shuffled(Item.all).slice(0, size - 1).map(i => offer('item', i.id)); break;
        case 'practise': offers = this.practisable.map(s => offer('practise', s.id)); break;
        case 'lamp': offers = [offer('rest'), ...this.practisable.map(s => offer('practise', s.id))]; break;
      }
      if (!offers.length) { this.earn(8); return; }
      this.rewards.push({ kind, offers });
      if (this.stage === 'map') this.stage = 'reward';
    }
    /** Health a rest at the lamp gives back. */
    get restHeals() { return Math.trunc(this.maxHp * (this.depth >= 6 ? 13 : 25) / 100); }
    needsRoom(o) { return o.k === 'skill' ? this.level(o.id) === 0 && this.skills.length >= Run.slots : o.k === 'item' ? this.items.length >= this.pocket : false; }
    /** Takes one thing on offer. When there is no room, `leaving` says which skill or item makes way. */
    take(o, leaving = null) {
      const reward = this.rewards[0];
      if (this.stage !== 'reward' || !reward || !reward.offers.some(x => x.k === o.k && x.id === o.id)) return;
      const full = this.needsRoom(o);
      if (full && leaving === null) return;
      const known = this.skills.find(s => s.id === o.id);
      switch (o.k) {
        case 'skill':
          if (known) known.level += 1;
          else if (full && leaving in this.skills) this.skills[leaving] = Learned(o.id);
          else this.skills.push(Learned(o.id));
          break;
        case 'practise': if (known) known.level += 1; break;
        case 'relic': this.keep(o.id); break;
        case 'item': if (full && leaving in this.items) this.items[leaving] = o.id; else this.items.push(o.id); break;
        case 'rest': this.heal(this.restHeals); break;
      }
      if (reward.kind.k === 'lamp' && this.has('twoLessons') && o.k === 'practise' && this.practisable.length) this.rewards.splice(1, 0, { kind: { k: 'practise' }, offers: this.practisable.map(s => offer('practise', s.id)) });
      this.nextReward();
    }
    skip() { if (this.stage === 'reward') this.nextReward(); }
    reroll() {
      const reward = this.rewards[0];
      if (this.stage !== 'reward' || this.rerolls <= 0 || !reward || !Reward.canReroll(reward)) return;
      this.rerolls -= 1;
      const rest = this.rewards.slice(1);
      this.rewards = [];
      this.offer(reward.kind);
      this.rewards.push(...rest);
    }
    nextReward() {
      this.rewards.shift();
      // What is on offer may have changed with what was just taken.
      if (this.rewards[0]?.kind.k === 'practise') this.rewards[0].offers = this.practisable.map(s => offer('practise', s.id));
      this.settleStage();
    }
    /** Shows waiting rewards, or goes back to the map. */
    settleStage() {
      while (this.rewards.length && !this.rewards[0].offers.length) { this.rewards.shift(); this.earn(8); }
      this.stage = this.rewards.length ? 'reward' : 'map';
    }

    // Checks
    /** What is added to the die for a way. */
    bonus(way, lampClose) { return (way.ability ? this.abilities[way.ability] : 0) + (lampClose ? Run.lampBonus : 0); }
    /** The chance of passing, from 0 to 1. */
    odds(way, lampClose) { return way.ability ? Math.min(19, Math.max(1, 21 - (way.target - this.bonus(way, lampClose)))) / 20 : 1; }
    canTry(way, lampClose) { return this.oil >= way.oil + (lampClose && way.ability ? Run.lampOil : 0); }
    attempt(index, lampClose) {
      const state = this.check;
      if (this.stage !== 'check' || !state || state.result) return;
      const way = Check.find(state.id).ways[index];
      if (!way) return;
      const close = lampClose && !!way.ability;
      if (!this.canTry(way, close)) return;
      this.addOil(-way.oil - (close ? Run.lampOil : 0));
      const plus = this.bonus(way, close), die = way.ability ? this.dice.between(1, 20) : null;
      const passed = die === null ? true : die === 20 || (die !== 1 && die + plus >= way.target);
      this.check = { id: state.id, result: { way: index, die, bonus: plus, passed } };
      if (way.ability && passed) { this.tally.checksPassed += 1; this.earn(2); }
      if (die === 20) this.earn(6);
    }
    /** Puts the result of a check into effect and moves on. */
    finishCheck() {
      const outcome = this.check && CheckState.outcome(this.check);
      if (this.stage !== 'check' || !outcome) return;
      const title = CheckState.check(this.check).title;
      this.check = null;
      this.stage = 'map';
      let foes = null;
      for (const { k, v: n } of outcome.effects) {
        switch (k) {
          case 'heal': this.heal(n); break;
          case 'hurt': this.hp -= n; break;
          case 'oil': this.addOil(n); break;
          case 'maxHp': this.grownHp += n; if (n > 0) this.hp += n; this.hp = Math.min(this.hp, this.maxHp); break;
          case 'item': this.gainItem(n ?? this.dice.pick(Item.all).id); break;
          case 'relic': this.offer({ k: 'relic', rare: false }); break;
          case 'skill': this.offer({ k: 'skill' }); break;
          case 'practise': this.offer({ k: 'practise' }); break;
          case 'embers': this.earn(n); break;
          case 'reveal': this.floor.lightAll(); break;
          case 'ability': this.abilities[n] += 1; break;
          case 'foes': foes = n; break;
        }
      }
      if (this.hp <= 0 && !this.surviveOnce()) { this.end(false, title); return; }
      if (foes) this.startFight({ k: 'foes', ids: foes, elite: false }); else this.settleStage();
    }

    // Items
    canUseItem(i) {
      if (!(i in this.items)) return false;
      const item = Item.find(this.items[i]);
      return this.stage === 'map' ? item.worksOnMap : this.stage === 'fight' && U.Fight.isYours(this.fight) && item.worksInFight;
    }
    spend(i) {
      this.tally.itemsUsed += 1;
      if (!(this.has('thrift') && this.dice.chance(1 / 3))) this.items.splice(i, 1);
    }
    useOnMap(i) {
      if (this.stage !== 'map' || !this.canUseItem(i)) return;
      const item = Item.find(this.items[i]), n = item.use.v;
      switch (item.use.k) {
        case 'heal': this.heal(n); break;
        case 'oil': { const was = this.isDark; this.addOil(n); if (was) this.floor.light(this.at, this.sight); break; }
        case 'reveal': this.floor.lightAll(); break;
        default: return;
      }
      this.note = item.name + ' used.';
      this.spend(i);
    }

    // Ending
    /** The one relic that will not let go yet. */
    surviveOnce() {
      if (!this.has('revive') || this.revived) return false;
      this.revived = true;
      this.hp = Math.trunc(this.maxHp / 3);
      return true;
    }
    end(won, cause) { this.won = won; this.ending = cause; this.hp = Math.max(0, this.hp); this.stage = 'over'; }
    giveUp() { this.end(false, 'You turned back'); }
    /** After a won fight: what it paid, and the way back to the map. */
    collect(elite, boss) {
      if (boss) {
        this.tally.bosses += 1;
        this.earn(25);
        if (this.floorNumber === Region.lastFloor) { this.earn(60); this.end(true, ''); return; }
        this.heal(Math.trunc(this.maxHp * 25 / 100));
        this.offer({ k: 'relic', rare: true });
      }
      if (elite) { this.tally.elites += 1; this.earn(6); this.offer({ k: 'relic', rare: false }); }
      this.offer({ k: 'skill' });
      if (this.dice.chance(0.25)) this.gainItem(this.dice.pick(Item.all).id);
      this.settleStage();
    }
  }
  Object.assign(U, { Run, Learned, Reward, CheckState });
})(globalThis.Undercroft ??= {});
