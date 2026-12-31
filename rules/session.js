// Port of Session.swift, plus export and import, which the phone version does not have.
(function (U) {
  'use strict';
  const { Run, Profile, Settings } = U;
  const readRun = o => { try { const r = Run.from(o); return r.isSound ? r : null; } catch { return null; } };
  const readProfile = o => { try { const p = Profile.from(o); return p.isSound ? p : null; } catch { return null; } };

  /** Everything between a key press and the rules. It knows nothing about the page's elements. */
  class Session {
    constructor(store) { this.store = store; this.open(); }
    open() {
      const { store } = this;
      this.page = 'guild'; this.run = null; this.payout = null; this.notice = null;
      this.settings = { ...Settings(), ...store.load('settings').value };
      const books = store.load('guild'), saved = store.load('run');
      this.profile = books.value ? readProfile(books.value) : new Profile();
      if (!this.profile) { store.setAside('guild'); books.damaged = true; this.profile = new Profile(); }
      const run = saved.value && readRun(saved.value);
      if (run) { if (run.stage === 'over') this.close(run); else this.run = run; }
      else if (saved.value || saved.damaged) {
        if (saved.value) store.setAside('run');
        this.notice = 'Your saved run could not be opened, so it was put away. What you have bought is safe.';
      }
      if (books.damaged) this.notice = "The Guild's books could not be read, so they were put away and new ones begun.";
    }
    get isUnderway() { return !!this.run && this.run.stage !== 'over'; }
    set(changes) { Object.assign(this.settings, changes); this.store.save(this.settings, 'settings'); }

    // Runs
    begin(seed = 1 + Math.floor(Math.random() * 2147483647)) {
      this.run = new Run(this.profile, seed);
      this.payout = null; this.notice = null;
      this.store.save(this.run, 'run');
      this.turnPage();
    }
    /** Does one thing in the run and saves it. The map and the fight play it back before calling `turnPage`. */
    act(change) {
      if (!this.isUnderway) return;
      const next = this.run.clone();
      change(next);
      this.run = next;
      if (next.stage === 'over') this.close(next); else this.store.save(next, 'run');
      if (this.page !== 'map' && this.page !== 'fight') this.turnPage();
    }
    takeMoments() { return this.run?.takeMoments() ?? []; }
    /** Shows the page the run is on now. */
    turnPage() { this.page = this.run ? this.run.stage : 'guild'; }
    /** Back to the Guild. A run that is not over stays where it is. */
    leave() { if (this.run?.stage === 'over') this.run = null; this.page = 'guild'; }
    close(run) {
      if (this.profile.closed !== run.id) { this.payout = this.profile.close(run); this.store.save(this.profile, 'guild'); }
      this.store.remove('run');
    }

    // The Guild
    change(edit) { edit(this.profile); this.store.save(this.profile, 'guild'); }
    buy(u) { this.change(p => p.buy(u)); }
    pickKit(kit) { this.change(p => { if (p.has(kit)) p.kit = kit; }); }
    pickDepth(depth) { this.change(p => { p.depth = Math.min(Math.max(0, depth), p.deepest); }); }
    eraseEverything() {
      this.profile = new Profile(); this.run = null; this.payout = null; this.page = 'guild';
      this.store.remove('run'); this.store.remove('guild');
    }

    // Export and import
    exportText() { return JSON.stringify({ game: 'undercroft-roguelite', version: 1, guild: this.profile, run: this.isUnderway ? this.run : null, settings: this.settings }); }
    /** Replaces everything with an exported file. Returns false, changing nothing, if the file is not one. */
    importText(text) {
      let o; try { o = JSON.parse(text); } catch { return false; }
      if (o?.game !== 'undercroft-roguelite' || o.version !== 1 || !o.guild || !readProfile(o.guild) || (o.run && !readRun(o.run))) return false;
      this.store.save(o.guild, 'guild');
      if (o.run) this.store.save(o.run, 'run'); else this.store.remove('run');
      const { timing, slow } = o.settings ?? {};
      this.store.save({ ...this.settings, timing: timing !== false, slow: slow === true }, 'settings');
      this.open();
      return true;
    }
  }
  U.Session = Session;
})(globalThis.Undercroft ??= {});
