// Port of Store.swift. Files become entries in localStorage, or in any object with the same three functions.
(function (U) {
  'use strict';
  const { Run, Region, Ability, Skill, Relic, Item, Villain, Check, Fight } = U;
  /** The Swift settings that make sense on a PC. Sound and vibration are not ported. */
  const Settings = () => ({ timing: true, slow: false, seenHelp: false });

  class Store {
    constructor(box) { this.box = box; }
    load(name) {
      const text = this.box.getItem('undercroft-' + name);
      if (text === null) return { value: null, damaged: false };
      try { const value = JSON.parse(text); if (value && typeof value === 'object') return { value, damaged: false }; } catch { }
      this.setAside(name);
      return { value: null, damaged: true };
    }
    /** What cannot be read is put aside, never trusted and never thrown away. */
    setAside(name) { const t = this.box.getItem('undercroft-' + name); if (t !== null) this.box.setItem(`undercroft-${name}-unreadable`, t); this.remove(name); }
    save(value, name) { try { this.box.setItem('undercroft-' + name, JSON.stringify(value)); return true; } catch { return false; } }
    remove(name) { this.box.removeItem('undercroft-' + name); }
  }
  class MemoryBox { #m = new Map(); getItem(k) { return this.#m.get(k) ?? null; } setItem(k, v) { this.#m.set(k, String(v)); } removeItem(k) { this.#m.delete(k); } }

  /** A saved run may be well formed and still name things this version does not have. */
  Object.defineProperty(Run.prototype, 'isSound', { get() {
    const knownMark = k => k.k === 'foes' ? k.ids.every(Villain.exists) : k.k === 'check' ? Check.exists(k.id) : k.k === 'item' ? Item.exists(k.id) : true;
    const knownOffer = o => o.k === 'skill' || o.k === 'practise' ? Skill.exists(o.id) : o.k === 'relic' ? Relic.exists(o.id) : o.k === 'item' ? Item.exists(o.id) : true;
    if (!(this.floorNumber >= 1 && this.floorNumber <= Region.lastFloor) || !this.floor.isOpen(this.at) || !(this.hp > 0 || this.stage === 'over') || !Ability.allCases.every(a => Number.isInteger(this.abilities[a]))) return false;
    if (!this.skills.every(s => Skill.exists(s.id) && s.level >= 1 && s.level <= Run.topLevel) || !this.relics.every(Relic.exists) || !this.items.every(Item.exists) || !this.floor.marks.every(m => knownMark(m.kind)) || !this.fight.foes.every(e => Villain.exists(e.kind))) return false;
    switch (this.stage) {
      case 'check': return !!this.check && Check.exists(this.check.id) && (!this.check.result || this.check.result.way in Check.find(this.check.id).ways);
      case 'reward': return this.rewards.length > 0 && this.rewards.every(r => r.offers.length > 0 && r.offers.every(knownOffer));
      case 'fight': return Fight.standing(this.fight).length > 0 && (!this.fight.swing || Skill.exists(this.fight.swing.skill));
      case 'map': case 'over': return true;
      default: return false;
    }
  } });
  Object.assign(U, { Store, MemoryBox, Settings });
})(globalThis.Undercroft ??= {});
